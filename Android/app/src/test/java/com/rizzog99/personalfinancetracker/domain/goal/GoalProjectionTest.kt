package com.rizzog99.personalfinancetracker.domain.goal

import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceFrequency
import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceRule
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Test

class GoalProjectionTest {
    private val zone = ZoneId.of("Europe/Rome")
    private val now = day("2026-10-10")
    private val start = day("2026-01-01")

    @Test
    fun ac01_plannedPaceUsesActiveRulesAndFallsBackToRecent() {
        val saved = listOf(
            transfer("2026-07-09", "1350"),
            transfer("2026-07-10", "150"),
            transfer("2026-08-05", "-150"),
            transfer("2026-09-05", "-150"),
        )
        val rules = listOf(
            rule("12", RecurrenceFrequency.WEEKLY),
            rule("200", interval = 2),
            rule("576", RecurrenceFrequency.YEARLY, end = "2026-10-10"),
            rule("500", end = "2026-10-09"),
        )
        val planned = project("3000", saved = saved, rules = rules)
        assertEquals(GoalPaceSource.PLANNED, planned.source)
        checkMoney("1800", planned.saved)
        checkMoney("200", planned.monthlyPace)
        assertEquals(GoalProjectionState.Estimated(YearMonth.parse("2027-03")), planned.state)

        val recent = project("3000", saved = saved, rules = rules.map { it.copy(endDate = day("2026-10-09")) })
        assertEquals(GoalPaceSource.RECENT, recent.source)
        checkMoney("150", recent.monthlyPace)
        assertEquals(GoalProjectionState.Estimated(YearMonth.parse("2027-05")), recent.state)
    }

    @Test
    fun ac01_youngGoalAndCurrencyUseOnlyContributingHistoryForPace() {
        val funded = project(
            "1000",
            created = day("2026-09-10"),
            saved = listOf(transfer("2026-09-12", "-108", "USD"), transfer("2026-10-10", "-100")),
        )
        checkMoney("200", funded.saved)
        checkMoney("200", funded.monthlyPace)

        val future = project(
            "1000",
            created = day("2026-09-10"),
            saved = listOf(transfer("2026-09-12", "-108", "USD"), transfer("2026-10-11", "-100")),
        )
        checkMoney("200", future.saved)
        checkMoney("100", future.monthlyPace)
        val foreignRule = rule("108").copy(currencyCode = "USD")
        checkMoney("100", project("500", rules = listOf(foreignRule)).monthlyPace)
    }

    @Test
    fun ac02_deadlineMonthsIncludeTodayAndRequiredRoundsUp() {
        val deadline = LocalDate.parse("2026-12-01")
        assertEquals(
            GoalProjectionState.OnTrack(YearMonth.parse("2026-12"), deadline),
            project("600", deadline = "2026-12-01", rules = listOf(rule("200"))).state,
        )
        assertEquals(
            GoalProjectionState.Behind(BigDecimal("286"), LocalDate.parse("2027-04-10")),
            project("3000", "2027-04-10", listOf(transfer("2026-09-05", "-1000")), listOf(rule("220"))).state,
        )
        assertEquals(
            GoalProjectionState.NeedsContribution(BigDecimal("300"), LocalDate.parse("2026-12-31")),
            project("900", "2026-12-31").state,
        )
        assertEquals(
            GoalProjectionState.OnTrack(YearMonth.parse("2026-10"), LocalDate.parse("2026-10-10")),
            project("600", "2026-10-10", rules = listOf(rule("600"))).state,
        )
        val annualDeadline = LocalDate.parse("2027-09-30")
        assertEquals(
            GoalProjectionState.OnTrack(YearMonth.from(annualDeadline), annualDeadline),
            project("1", annualDeadline.toString(), rules = listOf(rule("1", RecurrenceFrequency.YEARLY))).state,
        )
    }

    @Test
    fun ac03_overdueNoPaceAndCompleteHaveDistinctStates() {
        val recent = listOf(
            transfer("2026-08-05", "-100"), transfer("2026-09-05", "-100"), transfer("2026-10-05", "-100"),
        )
        assertEquals(
            GoalProjectionState.Overdue(YearMonth.parse("2028-02")),
            project("2000", "2026-09-10", recent).state,
        )
        assertEquals(GoalProjectionState.Overdue(null), project("2000", "2026-09-10").state)
        assertEquals(GoalProjectionState.NeedsContribution(null, null), project("800").state)
        assertEquals(
            GoalProjectionState.Reached,
            project("400", "2026-09-10", listOf(transfer("2026-10-05", "-450"))).state,
        )
    }

    private fun project(
        target: String,
        deadline: String? = null,
        saved: List<FinanceTransaction> = emptyList(),
        rules: List<RecurrenceRule> = emptyList(),
        created: Instant = start,
    ): GoalProjection {
        val goal = FinanceGoal("goal", "Japan", BigDecimal(target), deadline?.let(::day), "categoryIndigo", "star.fill", created)
        return goalProjection(goal, saved, rules, "EUR", now, zone)
    }

    private fun transfer(date: String, amount: String, currency: String = "EUR") = FinanceTransaction(
        id = date, timestamp = day(date), amount = BigDecimal(amount), note = "", categoryLabel = "→ Japan",
        categoryId = null, currencyCode = currency, goalId = "goal", recurrenceRuleId = null,
    )

    private fun rule(
        amount: String,
        frequency: RecurrenceFrequency = RecurrenceFrequency.MONTHLY,
        interval: Int = 1,
        end: String? = null,
    ) = RecurrenceRule(
        id = amount, frequency = frequency, interval = interval, startDate = day("2026-12-01"),
        endDate = end?.let(::day), lastMaterializedDate = null, amount = BigDecimal(amount), note = "",
        categoryLabel = "→ Japan", categoryId = null, currencyCode = "EUR", goalId = "goal",
    )

    private fun day(value: String) = LocalDate.parse(value).atTime(12, 0).atZone(zone).toInstant()

    private fun checkMoney(expected: String, actual: BigDecimal) = assertEquals(0, BigDecimal(expected).compareTo(actual))
}
