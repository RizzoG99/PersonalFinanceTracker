package com.rizzog99.personalfinancetracker.domain.dashboard

import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * #299, ported from iOS `CycleSummaryServiceTests` at b649dff. Pay cycle starts on day 1 unless
 * stated; "now" is 20 Apr 2024 00:00 in Europe/Rome.
 */
class CycleSummaryCalculatorTest {
    private val zone = ZoneId.of("Europe/Rome")
    private var ids = 0

    private fun date(day: Int, month: Int = 4, hour: Int = 0, year: Int = 2024): Instant =
        LocalDateTime.of(year, month, day, hour, 0).atZone(zone).toInstant()

    private fun tx(
        amount: String,
        day: Int,
        month: Int = 4,
        hour: Int = 0,
        category: String = "🛒 Groceries",
        goalId: String? = null,
        year: Int = 2024,
        currency: String = "EUR",
    ) = FinanceTransaction(
        id = "t${ids++}", timestamp = date(day, month, hour, year), amount = BigDecimal(amount), note = "",
        categoryLabel = category, categoryId = null, currencyCode = currency, goalId = goalId, recurrenceRuleId = null,
    )

    private fun summary(transactions: List<FinanceTransaction>, now: Instant = date(20), startDay: Int = 1) =
        CycleSummaryCalculator.compute(transactions, startDay, "EUR", now, zone)

    private fun money(expected: String, actual: BigDecimal) =
        assertEquals("expected $expected, was $actual", 0, BigDecimal(expected).compareTo(actual))

    private fun moneyList(expected: List<String>, actual: List<BigDecimal>) {
        assertEquals(expected.size, actual.size)
        expected.zip(actual).forEach { (e, a) -> money(e, a) }
    }

    @Test
    fun ac01_goalTransferIsSavedNotOut() {
        val s = summary(listOf(tx("2000", 1, category = "💼 Salary"), tx("-300", 5), tx("-200", 6, category = "→ Holiday", goalId = "g")))!!
        money("2000", s.income)
        money("300", s.out)
        money("1700", s.saved)
    }

    @Test
    fun ac01_nothingRecordedThisCycleHidesTheCard() {
        assertNull(summary(listOf(tx("-50", 5, 2))))
    }

    @Test
    fun ac01_aTransactionOnTheCyclesLastDayIsIncluded() {
        money("40", summary(listOf(tx("-40", 30, hour = 10)), now = date(30, hour = 12))!!.out)
    }

    @Test
    fun ac01_usesThePayCycleNotTheCalendarMonth() {
        val s = summary(listOf(tx("-40", 12), tx("-999", 5)), startDay = 10)!!
        assertEquals(LocalDate.of(2024, 4, 10), s.cycleStart)
        money("40", s.out)
    }

    @Test
    fun ac01_otherCurrenciesDoNotCount() {
        val s = summary(listOf(tx("2000", 1), tx("-300", 5), tx("-500", 6, currency = "USD")))!!
        money("300", s.out)
    }

    /** #154: comparing so-far against a whole earlier cycle read identical pace as a drop. */
    @Test
    fun ac02_identicalPaceAgainstAPartialEarlierCycleReadsOnTrack() {
        val april = listOf(1, 6, 11, 16).map { tx("-50", it) }
        val march = listOf(1, 6, 11, 16, 21, 26).map { tx("-50", it, 3) }
        val s = summary(april + march)!!
        money("200", s.usualSoFar)
        money("300", s.usualFullCycle)
        assertEquals(CyclePace.ON_TRACK, s.pace)
    }

    @Test
    fun ac02_futureDatedSpendingCountsAsOutButNotTowardsPace() {
        val s = summary(listOf(tx("-50", 10), tx("-5000", 25), tx("-50", 10, 3), tx("1", 1, 3)))!!
        money("5050", s.out)
        money("50", s.spentSoFar)
        assertEquals(CyclePace.ON_TRACK, s.pace)
    }

    @Test
    fun ac02_noVerdictInTheFirstWeek() {
        assertEquals(CyclePace.BUILDING, summary(listOf(tx("-500", 1), tx("-5", 1, 3)), now = date(2))!!.pace)
    }

    @Test
    fun ac02_anEarlierCycleWithNoSpendingSoFarGivesNoVerdict() {
        assertEquals(CyclePace.BUILDING, summary(listOf(tx("-100", 5), tx("1000", 1, 3)))!!.pace)
    }

    /** Jan 100, Feb 100, Mar 160 → usual 120; 140 is > +10 %. Against March alone it wouldn't be. */
    @Test
    fun ac02_usualIsTheAverageOfUpToThreeEarlierCycles() {
        val s = summary(listOf(tx("1", 1, 1), tx("-100", 5, 1), tx("-100", 5, 2), tx("-160", 5, 3), tx("-140", 5)))!!
        money("120", s.usualSoFar)
        assertEquals(CyclePace.FASTER, s.pace)
    }

    @Test
    fun ac02_onlyTheCurrentAndThreeComparisonCyclesCount() {
        val s = summary(
            listOf(
                tx("1", 1, 1, year = 2020, category = "Salary"), tx("-999", 2, 1, year = 2020, category = "Old"),
                tx("-10", 1, 1), tx("-20", 1, 2), tx("-30", 1, 3),
                tx("2000", 1, category = "Salary"), tx("-40", 10), tx("-50", 25),
                tx("-999", 1, 5),
            ),
        )!!
        money("2000", s.income)
        money("90", s.out)
        money("40", s.spentSoFar)
        assertEquals(CyclePace.FASTER, s.pace)
        money("20", s.usualSoFar)
        money("20", s.usualFullCycle)
        assertEquals(1, s.categories.size)
        assertEquals("🛒 Groceries", s.categories.single().label)
        money("40", s.categories.single().spent)
        money("20", s.categories.single().delta)
        moneyList(List(9) { "0" } + List(11) { "40" }, s.dailyCumulative)
        assertEquals(LocalDate.of(2024, 4, 1), s.cycleStart)
        assertEquals(LocalDate.of(2024, 5, 1), s.payday)
    }

    @Test
    fun ac02_cyclesBeforeRecordingStartedAreIgnored() {
        // Recording starts on 1 Mar: January and February would drag "usual" towards zero.
        val s = summary(listOf(tx("-100", 1, 3), tx("-100", 5)))!!
        money("100", s.usualSoFar)
        assertEquals(CyclePace.ON_TRACK, s.pace)
    }

    @Test
    fun ac03_fasterNamesTheTopTwoCategoriesAndProjectsFromTheUsual() {
        val s = summary(
            listOf(
                tx("-100", 5, category = "🍽️ Restaurants"), tx("-60", 6, category = "🚗 Transport"), tx("-50", 7),
                tx("-20", 1, 3, category = "🍽️ Restaurants"), tx("-20", 6, 3, category = "🚗 Transport"), tx("-50", 7, 3),
            ),
        )!!
        assertEquals(CyclePace.FASTER, s.pace)
        assertEquals(listOf("🍽️ Restaurants", "🚗 Transport"), s.drivers.map { it.label })
        moneyList(listOf("80", "40"), s.drivers.map { it.delta })
        money("210", s.projected)
        assertEquals(listOf("🍽️ Restaurants", "🚗 Transport", "🛒 Groceries"), s.categories.map { it.label })
        money("0", s.categories.last().delta)
    }

    @Test
    fun ac03_onTrackNamesNoDrivers() {
        val s = summary(listOf(tx("-100", 5), tx("-100", 1, 3)))!!
        assertEquals(CyclePace.ON_TRACK, s.pace)
        assertTrue(s.drivers.isEmpty())
    }

    /**
     * iOS's windowing fixture: start day 27, Europe/Rome, DST inside the cycle. The USD row of the
     * iOS fixture is EUR here (−10): Android counts the base currency only (D-01).
     */
    @Test
    fun ac04_nonZeroPayCycleAndPartialFirstCycleAgreeWithIos() {
        fun at(year: Int, month: Int, day: Int) = LocalDateTime.of(year, month, day, 12, 0).atZone(zone).toInstant()
        fun entry(amount: String, year: Int, month: Int, day: Int, category: String = "Groceries") = FinanceTransaction(
            id = "w${ids++}", timestamp = at(year, month, day), amount = BigDecimal(amount), note = "",
            categoryLabel = category, categoryId = null, currencyCode = "EUR", goalId = null, recurrenceRuleId = null,
        )
        val currentStart = LocalDate.of(2024, 3, 27).atStartOfDay(zone).toInstant()
        val payday = LocalDate.of(2024, 4, 27).atStartOfDay(zone).toInstant()
        val history = listOf(
            entry("1", 2020, 1, 1, "Salary"),
            entry("-999", 2023, 12, 26),
            entry("-10", 2023, 12, 27),
            entry("-20", 2024, 1, 27), entry("-30", 2024, 2, 27),
            FinanceTransaction("start", currentStart, BigDecimal("2000"), "", "Salary", null, "EUR", null, null),
            entry("-40", 2024, 3, 31),
            entry("-50", 2024, 4, 25),
            FinanceTransaction("payday", payday, BigDecimal("-999"), "", "Next cycle", null, "EUR", null, null),
        )
        val s = CycleSummaryCalculator.compute(history, 27, "EUR", at(2024, 4, 20), zone)!!
        money("2000", s.income)
        money("90", s.out)
        money("40", s.spentSoFar)
        money("20", s.usualSoFar)
        money("20", s.usualFullCycle)
        money("40", s.projected)
        assertEquals(CyclePace.FASTER, s.pace)
        assertEquals(LocalDate.of(2024, 3, 27), s.cycleStart)
        assertEquals(LocalDate.of(2024, 4, 27), s.payday)
        moneyList(List(4) { "0" } + List(21) { "40" }, s.dailyCumulative)
    }
}
