package com.rizzog99.personalfinancetracker.domain.dashboard

import com.rizzog99.personalfinancetracker.domain.paycycle.PayCycleService
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import java.math.BigDecimal
import java.math.MathContext
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

enum class CyclePace { BUILDING, ON_TRACK, FASTER }

/** Spent so far in one category, and the change against the usual at the same point. */
data class CategoryPace(
    /** The stored label ("🛒 Groceries"); localized at the display boundary. */
    val label: String,
    val spent: BigDecimal,
    val delta: BigDecimal,
)

/**
 * Home's This cycle card (#299, iOS `CycleSummary` at b649dff): this pay cycle's in / out / saved,
 * and whether spending runs faster than usual. Every amount positive.
 */
data class CycleSummary(
    val income: BigDecimal,
    /** Goal transfers excluded: money put towards a goal counts as saved, not spent. */
    val out: BigDecimal,
    /** [out] up to now: a future-dated row hasn't happened yet, so pace ignores it. */
    val spentSoFar: BigDecimal,
    val pace: CyclePace,
    /** Average of up to 3 earlier cycles at the same elapsed point, and over their whole length. */
    val usualSoFar: BigDecimal,
    val usualFullCycle: BigDecimal,
    /** Every category with spending so far this cycle, biggest first. */
    val categories: List<CategoryPace>,
    /** Cumulative spend per cycle day (day 1 first) up to today, for the forecast chart. */
    val dailyCumulative: List<BigDecimal>,
    val cycleStart: LocalDate,
    val payday: LocalDate,
) {
    val saved: BigDecimal get() = income - out

    /** Assumes the rest of the cycle goes as usual, so the forecast never contradicts the verdict. */
    val projected: BigDecimal get() = spentSoFar + usualFullCycle - usualSoFar

    /** Up to two categories driving a FASTER pace, biggest increase first. */
    val drivers: List<CategoryPace>
        get() = if (pace != CyclePace.FASTER) emptyList() else categories.filter { it.delta.signum() > 0 }.sortedByDescending { it.delta }.take(2)
}

/** Port of iOS `CycleSummaryService.compute` (`Utilities/CycleSummaryService.swift` at b649dff). */
object CycleSummaryCalculator {
    private val MIN_ELAPSED: Duration = Duration.ofDays(7)
    private val FASTER_RATIO = BigDecimal("1.1")
    private const val USUAL_CYCLES = 3L

    /** Null when the cycle has no income and no spending: the card has nothing to say. */
    fun compute(
        transactions: List<FinanceTransaction>,
        payCycleStartDay: Int,
        baseCurrency: String,
        now: Instant,
        zoneId: ZoneId,
    ): CycleSummary? {
        val today = now.atZone(zoneId).toLocalDate()
        val cycleStart = PayCycleService.financialMonthContaining(today, payCycleStartDay).start
        val payday = cycleStart.plusMonths(1)
        fun startOf(date: LocalDate): Instant = date.atStartOfDay(zoneId).toInstant()
        val start = startOf(cycleStart)
        val end = startOf(payday)
        val elapsed = Duration.between(start, now)

        // An earlier cycle counts only if recording had started by then: a partial first cycle
        // (or a gap before an old import) would drag "usual" towards zero.
        val firstRecorded = transactions.minOfOrNull { it.timestamp }?.atZone(zoneId)?.toLocalDate()?.let(::startOf) ?: now
        val previous = (1..USUAL_CYCLES).mapNotNull { offset ->
            val from = cycleStart.minusMonths(offset)
            startOf(from).takeIf { it >= firstRecorded }?.let { it to startOf(from.plusMonths(1)) }
        }

        var income = BigDecimal.ZERO
        var out = BigDecimal.ZERO
        var spentSoFar = BigDecimal.ZERO
        var usualSoFarTotal = BigDecimal.ZERO
        var usualFullTotal = BigDecimal.ZERO
        val currentByCategory = linkedMapOf<String, BigDecimal>()
        val usualByCategory = mutableMapOf<String, BigDecimal>()
        val todayIndex = maxOf(0L, ChronoUnit.DAYS.between(cycleStart, today)).toInt()
        val daily = MutableList(todayIndex + 1) { BigDecimal.ZERO }

        // ponytail: base currency only (D-01) — Android has no FX to convert the rest.
        for (transaction in transactions) {
            if (transaction.currencyCode != baseCurrency) continue
            val time = transaction.timestamp
            val amount = transaction.amount
            // Same key as iOS's Insights explorer: an empty label groups as "Other".
            val key = transaction.categoryLabel.ifEmpty { "Other" }
            if (time >= start && time < end) {
                if (amount.signum() > 0) { income += amount; continue }
                if (amount.signum() == 0 || transaction.goalId != null) continue
                out -= amount
                if (time >= now) continue
                spentSoFar -= amount
                currentByCategory[key] = (currentByCategory[key] ?: BigDecimal.ZERO) - amount
                val day = ChronoUnit.DAYS.between(cycleStart, time.atZone(zoneId).toLocalDate()).toInt()
                daily[minOf(day, todayIndex)] = daily[minOf(day, todayIndex)] - amount
            } else if (amount.signum() < 0 && transaction.goalId == null) {
                val cycle = previous.firstOrNull { (from, to) -> time >= from && time < to } ?: continue
                usualFullTotal -= amount
                if (time < cycle.first.plus(elapsed)) {
                    usualSoFarTotal -= amount
                    usualByCategory[key] = (usualByCategory[key] ?: BigDecimal.ZERO) - amount
                }
            }
        }
        if (income.signum() <= 0 && out.signum() <= 0) return null

        val count = BigDecimal(previous.size)
        fun average(total: BigDecimal) = if (previous.isEmpty()) BigDecimal.ZERO else total.divide(count, MathContext.DECIMAL64)
        val usualSoFar = average(usualSoFarTotal)
        val usualFullCycle = average(usualFullTotal)

        val pace = when {
            elapsed < MIN_ELAPSED || usualSoFar.signum() <= 0 -> CyclePace.BUILDING
            spentSoFar > usualSoFar * FASTER_RATIO -> CyclePace.FASTER
            else -> CyclePace.ON_TRACK
        }
        val categories = currentByCategory.map { (label, spent) ->
            CategoryPace(label, spent, if (previous.isEmpty()) BigDecimal.ZERO else spent - average(usualByCategory[label] ?: BigDecimal.ZERO))
        }.sortedByDescending { it.spent }

        var running = BigDecimal.ZERO
        val cumulative = daily.map { running += it; running }

        return CycleSummary(
            income = income, out = out, spentSoFar = spentSoFar, pace = pace,
            usualSoFar = usualSoFar, usualFullCycle = usualFullCycle, categories = categories,
            dailyCumulative = cumulative, cycleStart = cycleStart, payday = payday,
        )
    }
}
