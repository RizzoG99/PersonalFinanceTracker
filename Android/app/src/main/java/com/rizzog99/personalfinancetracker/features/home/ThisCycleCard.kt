package com.rizzog99.personalfinancetracker.features.home

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.TrendingUp
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.HourglassEmpty
import androidx.compose.material.icons.automirrored.outlined.ShowChart
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.dp
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.dashboard.CycleSummary
import com.rizzog99.personalfinancetracker.domain.dashboard.CyclePace
import com.rizzog99.personalfinancetracker.domain.dashboard.SafeToSpendCalculator
import com.rizzog99.personalfinancetracker.ui.components.FinanceCard
import com.rizzog99.personalfinancetracker.ui.components.categoryDisplayName
import com.rizzog99.personalfinancetracker.ui.formatters.formatCompactCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatDayMonth
import com.rizzog99.personalfinancetracker.ui.theme.LocalFinanceExtendedColors
import java.math.BigDecimal
import java.time.LocalDate
import java.time.temporal.ChronoUnit

const val THIS_CYCLE_CARD_TAG = "thisCycleCard"
const val CYCLE_FORECAST_TAG = "cycleForecast"

private const val MASK = "••••"

private val largeText @Composable get() = LocalDensity.current.fontScale >= 1.3f

@Composable
private fun paceColor(pace: CyclePace): Color = when (pace) {
    CyclePace.BUILDING -> MaterialTheme.colorScheme.onSurfaceVariant
    CyclePace.ON_TRACK -> LocalFinanceExtendedColors.current.positive
    CyclePace.FASTER -> LocalFinanceExtendedColors.current.negative
}

/**
 * Home's This cycle card (#299, iOS `MonthCardView` at b649dff): "How am I doing this cycle?" — in /
 * out / saved, a pace verdict and one forecast sentence. The whole card opens the forecast detail.
 */
@Composable
internal fun ThisCycleCard(summary: CycleSummary, currencyCode: String, hideAmounts: Boolean, onOpen: () -> Unit) {
    val hint = stringResource(R.string.cycle_open_forecast)
    CompositionLocalProvider(LocalCycleCurrency provides currencyCode) { ThisCycleCardContent(summary, hideAmounts, hint, onOpen) }
}

@Composable
private fun ThisCycleCardContent(summary: CycleSummary, hideAmounts: Boolean, hint: String, onOpen: () -> Unit) {
    FinanceCard(
        modifier = Modifier
            .testTag(THIS_CYCLE_CARD_TAG)
            .clickable(role = Role.Button, onClickLabel = hint, onClick = onOpen)
            .semantics(mergeDescendants = true) {},
    ) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(20.dp)) {
            val stackPace = largeText || maxWidth < 260.dp
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.this_cycle),
                        style = MaterialTheme.typography.titleSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    // Narrow panes and larger text need a separate line for the pace label.
                    if (!stackPace) PaceLabel(summary.pace)
                    Icon(
                        Icons.AutoMirrored.Outlined.ArrowForward,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(start = 8.dp).size(18.dp),
                    )
                }
                if (stackPace) PaceLabel(summary.pace)
                Amounts(summary, hideAmounts)
                forecastSentence(summary, hideAmounts)?.let {
                    Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun PaceLabel(pace: CyclePace) {
    val (text, icon) = when (pace) {
        CyclePace.BUILDING -> R.string.cycle_pace_building to Icons.Outlined.HourglassEmpty
        CyclePace.ON_TRACK -> R.string.cycle_pace_on_track to Icons.Outlined.CheckCircle
        CyclePace.FASTER -> R.string.cycle_pace_faster to Icons.AutoMirrored.Outlined.TrendingUp
    }
    val color = paceColor(pace)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(18.dp))
        Text(stringResource(text), style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, color = color)
    }
}

/** No income: only Out — the Safe to Spend card above already explains the missing salary. */
@Composable
private fun Amounts(summary: CycleSummary, hideAmounts: Boolean) {
    val hasIncome = summary.income.signum() > 0
    val saved = summary.saved
    val savedColor = if (saved.signum() < 0) LocalFinanceExtendedColors.current.negative else LocalFinanceExtendedColors.current.positive
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        // Side by side when there's room; a column at large text or in a narrow pane (beside the
        // wide-layout forecast panel).
        val stacked = largeText || maxWidth < 300.dp
        val items: List<@Composable (Modifier) -> Unit> = buildList {
            if (hasIncome) add { m -> AmountItem(stringResource(R.string.cycle_in), summary.income, hideAmounts, MaterialTheme.colorScheme.onSurface, m) }
            add { m -> AmountItem(stringResource(R.string.cycle_out), summary.out, hideAmounts, MaterialTheme.colorScheme.onSurface, m) }
            if (hasIncome) add { m -> AmountItem(stringResource(R.string.cycle_saved), saved, hideAmounts, savedColor, m) }
        }
        if (stacked) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) { items.forEach { it(Modifier) } }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) { items.forEach { it(Modifier.weight(1f)) } }
        }
    }
}

@Composable
private fun AmountItem(label: String, value: BigDecimal, hideAmounts: Boolean, color: Color, modifier: Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(
            if (hideAmounts) MASK else formatCurrency(value, CURRENCY),
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            color = color,
        )
    }
}

/** Home's base currency, provided once by the card and the detail rather than threaded through every row. */
private val LocalCycleCurrency = staticCompositionLocalOf { "EUR" }
private val CURRENCY: String @Composable get() = LocalCycleCurrency.current

/** Same basis as the verdict (`projected`), so the two never disagree. */
@Composable
private fun forecastSentence(summary: CycleSummary, hideAmounts: Boolean): String? {
    if (summary.pace == CyclePace.BUILDING) return null
    val diff = summary.projected - summary.usualFullCycle
    val amount = if (hideAmounts) MASK else formatCompactCurrency(diff.abs(), CURRENCY)
    val sentence = when (diff.signum()) {
        1 -> stringResource(R.string.cycle_forecast_above, amount)
        -1 -> stringResource(R.string.cycle_forecast_below, amount)
        else -> stringResource(R.string.cycle_forecast_in_line)
    }
    val drivers = summary.drivers.map { driver ->
        val delta = if (hideAmounts) MASK else formatCompactCurrency(driver.delta, CURRENCY)
        "${categoryDisplayName(driver.label)} (+$delta)"
    }
    return when (drivers.size) {
        2 -> sentence + " " + stringResource(R.string.cycle_mostly_two, drivers[0], drivers[1])
        1 -> sentence + " " + stringResource(R.string.cycle_mostly_one, drivers[0])
        else -> sentence
    }
}

/**
 * The card's detail (iOS `CycleForecastSheet` at b649dff): spending so far, where it's heading, the
 * usual, and where it went per category. Hosted in a sheet (compact) or the side panel (wide).
 */
@Composable
internal fun CycleForecastDetail(
    summary: CycleSummary,
    today: LocalDate,
    currencyCode: String,
    hideAmounts: Boolean,
    modifier: Modifier = Modifier,
) {
    CompositionLocalProvider(LocalCycleCurrency provides currencyCode) {
        Column(modifier.testTag(CYCLE_FORECAST_TAG), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            ForecastCard(summary, today, hideAmounts)
            if (summary.categories.isNotEmpty()) CategoriesCard(summary, hideAmounts)
        }
    }
}

@Composable
private fun ForecastCard(summary: CycleSummary, today: LocalDate, hideAmounts: Boolean) {
    val hasUsual = summary.pace != CyclePace.BUILDING
    val currency = CURRENCY
    fun money(value: BigDecimal) = if (hideAmounts) MASK else formatCurrency(value, currency)
    FinanceCard {
        Column(Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            val daysLeft = SafeToSpendCalculator.daysLeft(today, summary.payday).toInt()
            val header: @Composable () -> Unit = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(Icons.AutoMirrored.Outlined.ShowChart, contentDescription = null, modifier = Modifier.size(18.dp))
                    Text(
                        stringResource(R.string.cycle_at_this_pace),
                        modifier = Modifier.semantics { heading() },
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
            val days: @Composable () -> Unit = {
                Text(
                    pluralStringResource(R.plurals.cycle_days_left, daysLeft, daysLeft),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (largeText) {
                header(); days()
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f)) { header() }
                    days()
                }
            }
            // The chart is hidden from TalkBack (its figures are repeated as text below) and, with
            // amounts hidden, not drawn at all: iOS blurs it, and `Modifier.blur` needs API 31 (D-07).
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                if (!hideAmounts) CycleChart(summary, hasUsual)
                val start = formatDayMonth(summary.cycleStart)
                val payday = stringResource(R.string.cycle_payday, formatDayMonth(summary.payday))
                val dateStyle = MaterialTheme.typography.bodySmall
                val dateColor = MaterialTheme.colorScheme.onSurfaceVariant
                if (largeText) {
                    Text(start, style = dateStyle, color = dateColor)
                    Text(payday, style = dateStyle, color = dateColor)
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(start, modifier = Modifier.weight(1f), style = dateStyle, color = dateColor)
                        Text(payday, style = dateStyle, color = dateColor)
                    }
                }
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            if (hasUsual) {
                val diff = summary.projected - summary.usualFullCycle
                Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(money(summary.projected), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text(stringResource(R.string.cycle_expected_by_payday), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        stringResource(R.string.cycle_usually, money(summary.usualFullCycle), money(summary.usualSoFar)),
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(top = 6.dp),
                    )
                    // Red only with a "faster" verdict: a few % over while on track isn't a warning.
                    val diffColor = if (summary.pace == CyclePace.FASTER && diff.signum() > 0) LocalFinanceExtendedColors.current.negative else MaterialTheme.colorScheme.onSurfaceVariant
                    Text(
                        when (diff.signum()) {
                            0 -> stringResource(R.string.cycle_in_line)
                            1 -> stringResource(R.string.cycle_plus_vs_usual, money(diff))
                            else -> stringResource(R.string.cycle_minus_vs_usual, money(diff.abs()))
                        },
                        style = MaterialTheme.typography.bodySmall,
                        fontWeight = FontWeight.Bold,
                        color = diffColor,
                        modifier = Modifier.padding(top = 6.dp),
                    )
                }
            } else {
                Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(money(summary.spentSoFar), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                    Text(stringResource(R.string.cycle_spent_so_far), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(stringResource(R.string.cycle_not_enough_history), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 4.dp))
                }
            }
        }
    }
}

/**
 * Cumulative spend so far (area + line, "today" dot), then — once there is a usual — a dashed
 * projection to payday and a dashed "usual total" rule. Axes hidden as on iOS.
 */
@Composable
private fun CycleChart(summary: CycleSummary, hasUsual: Boolean) {
    val trend = paceColor(summary.pace)
    val dim = MaterialTheme.colorScheme.onSurfaceVariant
    val labelStyle = MaterialTheme.typography.labelSmall.copy(color = dim)
    val measurer = rememberTextMeasurer()
    val todayLabel = stringResource(R.string.cycle_today)
    val usualLabel = stringResource(R.string.cycle_usual_total)
    val cycleDays = maxOf(2, ChronoUnit.DAYS.between(summary.cycleStart, summary.payday).toInt())
    val points = summary.dailyCumulative.map { it.toFloat() }
    val projected = summary.projected.toFloat()
    val usual = summary.usualFullCycle.toFloat()
    val top = maxOf(points.maxOrNull() ?: 0f, if (hasUsual) maxOf(projected, usual) else 0f, 1f) * 1.15f
    Canvas(Modifier.fillMaxWidth().height(180.dp).clearAndSetSemantics {}) {
        fun x(day: Int) = (day - 1).toFloat() / (cycleDays - 1) * size.width
        fun y(value: Float) = size.height - value / top * size.height
        if (points.isEmpty()) return@Canvas
        val line = Path().apply { points.forEachIndexed { i, v -> if (i == 0) moveTo(x(1), y(v)) else lineTo(x(i + 1), y(v)) } }
        val area = Path().apply { addPath(line); lineTo(x(points.size), size.height); lineTo(x(1), size.height); close() }
        drawPath(area, trend.copy(alpha = 0.2f))
        drawPath(line, trend, style = Stroke(width = 2.dp.toPx()))
        val last = Offset(x(points.size), y(points.last()))
        if (hasUsual) {
            drawLine(trend.copy(alpha = 0.5f), last, Offset(x(cycleDays), y(projected)), strokeWidth = 1.5.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(12f, 12f)))
            drawLine(dim.copy(alpha = 0.5f), Offset(0f, y(usual)), Offset(size.width, y(usual)), strokeWidth = 1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(9f, 9f)))
            val usualText = measurer.measure(usualLabel, labelStyle)
            drawText(usualText, topLeft = Offset(0f, (y(usual) - usualText.size.height - 2.dp.toPx()).coerceAtLeast(0f)))
        }
        drawCircle(trend, radius = 4.dp.toPx(), center = last)
        val todayText = measurer.measure(todayLabel, labelStyle)
        drawText(
            todayText,
            topLeft = Offset(
                (last.x + 4.dp.toPx()).coerceAtMost(size.width - todayText.size.width),
                (last.y + 4.dp.toPx()).coerceAtMost(size.height - todayText.size.height),
            ),
        )
    }
}

/** Where this cycle's spending went, per category, against the usual at the same point. */
@Composable
private fun CategoriesCard(summary: CycleSummary, hideAmounts: Boolean) {
    FinanceCard {
        Column(Modifier.fillMaxWidth().padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(
                stringResource(R.string.cycle_where_going),
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.semantics { heading() },
            )
            summary.categories.forEach { row ->
                val stacked = largeText
                val value: @Composable () -> Unit = {
                    Column(horizontalAlignment = if (stacked) Alignment.Start else Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(if (hideAmounts) MASK else formatCurrency(row.spent, CURRENCY), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold)
                        if (summary.pace != CyclePace.BUILDING) Delta(row.delta, summary.pace, hideAmounts)
                    }
                }
                val merged = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}
                if (stacked) {
                    Column(merged, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(categoryDisplayName(row.label), style = MaterialTheme.typography.bodyMedium)
                        value()
                    }
                } else {
                    Row(merged, verticalAlignment = Alignment.Top) {
                        Text(categoryDisplayName(row.label), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
                        Spacer(Modifier.width(12.dp))
                        value()
                    }
                }
            }
        }
    }
}

/** Red only for increases while the verdict is "faster", same rule as the forecast difference. */
@Composable
private fun Delta(value: BigDecimal, pace: CyclePace, hideAmounts: Boolean) {
    val currency = CURRENCY
    fun money(v: BigDecimal) = if (hideAmounts) MASK else formatCurrency(v, currency)
    Text(
        when (value.signum()) {
            0 -> stringResource(R.string.cycle_as_usual)
            1 -> stringResource(R.string.cycle_plus_vs_usual, money(value))
            else -> stringResource(R.string.cycle_minus_vs_usual, money(value.abs()))
        },
        style = MaterialTheme.typography.bodySmall,
        color = if (value.signum() > 0 && pace == CyclePace.FASTER) LocalFinanceExtendedColors.current.negative else MaterialTheme.colorScheme.onSurfaceVariant,
    )
}
