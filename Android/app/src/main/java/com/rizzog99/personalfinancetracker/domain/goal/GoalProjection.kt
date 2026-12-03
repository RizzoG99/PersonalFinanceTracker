package com.rizzog99.personalfinancetracker.domain.goal

import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceFrequency
import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceRule
import com.rizzog99.personalfinancetracker.domain.recurrence.isActive
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import java.math.BigDecimal
import java.math.MathContext.DECIMAL128
import java.math.RoundingMode
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.temporal.ChronoUnit

enum class GoalPaceSource { PLANNED, RECENT }

sealed interface GoalProjectionState {
    data object Reached : GoalProjectionState
    data class Estimated(val eta: YearMonth) : GoalProjectionState
    data class OnTrack(val eta: YearMonth, val deadline: LocalDate) : GoalProjectionState
    data class Behind(val required: BigDecimal, val deadline: LocalDate) : GoalProjectionState
    data class NeedsContribution(val required: BigDecimal?, val deadline: LocalDate?) : GoalProjectionState
    data class Overdue(val eta: YearMonth?) : GoalProjectionState
}

data class GoalProjection(
    val saved: BigDecimal,
    val monthlyPace: BigDecimal,
    val source: GoalPaceSource,
    val state: GoalProjectionState,
)

/** Transactions and rules are scoped to this goal by the caller. Mirrors frozen iOS GoalProjection.swift. */
fun goalProjection(
    goal: FinanceGoal,
    transactions: List<FinanceTransaction>,
    rules: List<RecurrenceRule>,
    baseCurrency: String,
    now: Instant,
    zone: ZoneId,
): GoalProjection {
    val localNow = now.atZone(zone)
    val today = localNow.toLocalDate()
    val startOfToday = today.atStartOfDay(zone).toInstant()
    val windowStart = localNow.minusMonths(3)
    val transactionsInBase = transactions.map { it to convertGoalAmount(it.amount.abs(), it.currencyCode, baseCurrency) }
    val saved = transactionsInBase.fold(BigDecimal.ZERO) { total, (_, amount) -> total + amount }
    val planned = rules.asSequence()
        .filter { it.isActive(startOfToday) }
        .fold(BigDecimal.ZERO) { total, rule ->
            total + convertGoalAmount(rule.monthlyEquivalent(), rule.currencyCode, baseCurrency)
        }
    val source = if (planned.signum() > 0) GoalPaceSource.PLANNED else GoalPaceSource.RECENT
    val monthlyPace = if (source == GoalPaceSource.PLANNED) {
        planned
    } else {
        val recentTotal = transactionsInBase.asSequence()
            .filter { (transaction, _) -> transaction.timestamp >= windowStart.toInstant() && transaction.timestamp <= now }
            .fold(BigDecimal.ZERO) { total, (_, amount) -> total + amount }
        val firstTransfer = transactions.minOfOrNull { it.timestamp } ?: goal.createdAt
        val historyStart = maxOf(windowStart.toInstant(), minOf(goal.createdAt, firstTransfer)).atZone(zone)
        val days = ChronoUnit.DAYS.between(historyStart, localNow).toBigDecimal()
        // The frozen iOS calculation uses an average 30.44-day month, bounded to 1–3 months.
        val months = days.divide(BigDecimal("30.44"), DECIMAL128).coerceIn(BigDecimal.ONE, BigDecimal(3))
        recentTotal.divide(months, DECIMAL128)
    }

    val remaining = goal.targetAmount - saved
    val month = YearMonth.from(today)
    val deadline = goal.deadline?.atZone(zone)?.toLocalDate()
    val payments = if (monthlyPace.signum() > 0 && remaining.signum() > 0) {
        // Round at the same precision as the pace before taking the ceiling. For example, an
        // annual €1 contributes a repeating decimal per month and still needs exactly 12 payments.
        remaining.divide(monthlyPace, DECIMAL128).setScale(0, RoundingMode.CEILING)
    } else {
        null
    }
    val eta = payments?.subtract(BigDecimal.ONE)?.let { months ->
        // YearMonth cannot represent dates beyond its supported range.
        val supportedMonths = month.until(YearMonth.of(java.time.Year.MAX_VALUE, 12), ChronoUnit.MONTHS)
        month.plusMonths(months.min(supportedMonths.toBigDecimal()).longValueExact())
    }
    val state = when {
        remaining.signum() <= 0 -> GoalProjectionState.Reached
        deadline != null && deadline < today -> GoalProjectionState.Overdue(eta)
        deadline != null -> {
            val monthsLeft = (month.until(YearMonth.from(deadline), ChronoUnit.MONTHS) + 1).toBigDecimal()
            val required = remaining.divide(monthsLeft, 0, RoundingMode.CEILING)
            when {
                eta == null -> GoalProjectionState.NeedsContribution(required, deadline)
                requireNotNull(payments) <= monthsLeft -> GoalProjectionState.OnTrack(eta, deadline)
                else -> GoalProjectionState.Behind(required, deadline)
            }
        }
        eta != null -> GoalProjectionState.Estimated(eta)
        else -> GoalProjectionState.NeedsContribution(null, null)
    }
    return GoalProjection(saved, monthlyPace, source, state)
}

private fun RecurrenceRule.monthlyEquivalent(): BigDecimal {
    if (interval <= 0) return BigDecimal.ZERO
    val amount = amount.abs()
    val intervals = interval.toBigDecimal()
    return when (frequency) {
        RecurrenceFrequency.MONTHLY -> amount.divide(intervals, DECIMAL128)
        RecurrenceFrequency.WEEKLY -> (amount * BigDecimal(52)).divide(intervals * BigDecimal(12), DECIMAL128)
        RecurrenceFrequency.YEARLY -> amount.divide(intervals * BigDecimal(12), DECIMAL128)
    }
}

// Frozen goal parity rates, from iOS CurrencyService.swift at b649dfff. No live FX lookup.
private val rates = mapOf(
    "EUR" to BigDecimal.ONE,
    "USD" to BigDecimal("1.08"),
    "GBP" to BigDecimal("0.85"),
    "JPY" to BigDecimal("162"),
    "AUD" to BigDecimal("1.65"),
    "CAD" to BigDecimal("1.47"),
    "CHF" to BigDecimal("0.95"),
    "CNY" to BigDecimal("7.8"),
)

private fun convertGoalAmount(amount: BigDecimal, from: String, to: String): BigDecimal {
    if (from == to) return amount
    val sourceRate = rates[from] ?: return amount
    val targetRate = rates[to] ?: return amount
    return (amount * targetRate).divide(sourceRate, DECIMAL128)
}
