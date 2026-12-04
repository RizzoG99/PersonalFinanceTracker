package com.rizzog99.personalfinancetracker.features.insights

import android.text.format.DateFormat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Button
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.goal.GoalPaceSource
import com.rizzog99.personalfinancetracker.domain.goal.GoalProjection
import com.rizzog99.personalfinancetracker.domain.goal.GoalProjectionState
import com.rizzog99.personalfinancetracker.domain.money.AmountInput
import com.rizzog99.personalfinancetracker.ui.components.FinanceCard
import com.rizzog99.personalfinancetracker.ui.components.categoryIconFor
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatWholeCurrency
import java.math.BigDecimal
import java.math.MathContext
import java.text.NumberFormat
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.ChronoUnit
import java.util.Currency

@Composable
internal fun GoalGrid(
    goals: List<GoalProgress>,
    currencyCode: String,
    today: LocalDate,
    zone: ZoneId,
    onSelectGoal: (GoalProgress) -> Unit,
) {
    val fontScale = LocalDensity.current.fontScale
    val gap = 12.dp
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = when {
            fontScale >= 1.3f || maxWidth < 320.dp -> 1
            else -> ((maxWidth + gap) / (240.dp + gap)).toInt().coerceIn(2, 3)
        }.coerceAtMost(goals.size.coerceAtLeast(1))
        Column(verticalArrangement = Arrangement.spacedBy(gap)) {
            goals.chunked(columns).forEach { goalsInRow ->
                Row(
                    modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(gap),
                ) {
                    goalsInRow.forEach { progress ->
                        GoalCard(
                            progress, currencyCode, today, zone,
                            modifier = Modifier.weight(1f).fillMaxHeight(),
                            onClick = { onSelectGoal(progress) },
                        )
                    }
                    repeat(columns - goalsInRow.size) {
                        Spacer(Modifier.weight(1f))
                    }
                }
            }
        }
    }
}

@Composable
private fun GoalCard(
    progress: GoalProgress,
    currencyCode: String,
    today: LocalDate,
    zone: ZoneId,
    modifier: Modifier,
    onClick: () -> Unit,
) {
    val goal = progress.goal
    val accent = goalColor(goal.colorToken)
    val locale = LocalConfiguration.current.locales[0]
    val fraction = progress.fraction()
    val daysLeft = goal.deadline?.atZone(zone)?.toLocalDate()
        ?.let { ChronoUnit.DAYS.between(today, it) }?.takeIf { it >= 0 }
    val copy = projectionCopy(progress.projection, currencyCode, today.year)
    FinanceCard(modifier.testTag("goal-card-${goal.id}").clickable(role = Role.Button, onClick = onClick)) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Icon(categoryIconFor(goal.iconToken), null, tint = accent)
                Spacer(Modifier.weight(1f))
                daysLeft?.let {
                    Text(
                        pluralStringResource(R.plurals.goal_days_left, it.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), it),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            Text(goal.name, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.titleSmall)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FlatProgressTrack(fraction, accent, Modifier.weight(1f).height(6.dp))
                Text(NumberFormat.getPercentInstance(locale).format(fraction), style = MaterialTheme.typography.labelSmall)
            }
            val saved = formatWholeCurrency(progress.currentAmount, currencyCode, locale)
            val target = formatWholeCurrency(goal.targetAmount, currencyCode, locale)
            Text(
                stringResource(R.string.goal_card_amounts, saved, target),
                style = MaterialTheme.typography.labelSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Row(
                modifier = Modifier.clearAndSetSemantics { text = AnnotatedString(copy.sentence ?: copy.short) },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                if (progress.projection.state is GoalProjectionState.Behind) {
                    Icon(Icons.Outlined.Warning, null, Modifier.size(14.dp), tint = MaterialTheme.colorScheme.error)
                }
                Text(
                    copy.short,
                    style = MaterialTheme.typography.labelMedium,
                    color = if (progress.projection.state is GoalProjectionState.Overdue) MaterialTheme.colorScheme.error
                    else MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
internal fun GoalDetailContent(
    progress: GoalProgress,
    currencyCode: String,
    today: LocalDate,
    zone: ZoneId,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onAddFunds: (BigDecimal, (Boolean) -> Unit) -> Unit,
    modifier: Modifier = Modifier,
) {
    val goal = progress.goal
    val locale = LocalConfiguration.current.locales[0]
    val copy = projectionCopy(progress.projection, currencyCode, today.year)
    val accent = goalColor(goal.colorToken)
    val reached = progress.projection.state == GoalProjectionState.Reached
    var enteringFunds by rememberSaveable(goal.id) { mutableStateOf(false) }
    var contribution by rememberSaveable(goal.id) { mutableStateOf("") }
    var saveFailed by rememberSaveable(goal.id) { mutableStateOf(false) }
    var saving by remember(goal.id) { mutableStateOf(false) }
    val amount = AmountInput.parse(contribution)?.takeIf { it.signum() > 0 }
    Column(modifier.fillMaxWidth().testTag("goal-detail"), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(categoryIconFor(goal.iconToken), null, tint = accent, modifier = Modifier.size(28.dp))
            Text(
                goal.name,
                style = MaterialTheme.typography.headlineSmall,
                modifier = Modifier.weight(1f).padding(start = 12.dp).semantics { heading() },
            )
            IconButton(onClick = onEdit) { Icon(Icons.Outlined.Edit, stringResource(R.string.edit_goal)) }
            IconButton(onClick = onDelete) { Icon(Icons.Outlined.Delete, stringResource(R.string.delete_goal)) }
        }
        val fraction = progress.fraction()
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            FlatProgressTrack(fraction, accent, Modifier.weight(1f).height(8.dp))
            Text(NumberFormat.getPercentInstance(locale).format(fraction), style = MaterialTheme.typography.titleSmall)
        }
        FinanceCard {
            Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                GoalValue(R.string.goal_saved, formatCurrency(progress.currentAmount, currencyCode, locale))
                GoalValue(R.string.goal_target, formatCurrency(goal.targetAmount, currencyCode, locale))
                goal.deadline?.atZone(zone)?.toLocalDate()?.let { deadline ->
                    HorizontalDivider()
                    GoalValue(R.string.goal_deadline, DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(locale).format(deadline))
                }
            }
        }
        if (reached) {
            FinanceCard {
                Column(
                    Modifier.fillMaxWidth().padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite },
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Icon(Icons.Outlined.Check, null, tint = accent)
                    Text(stringResource(R.string.goal_reached_title), style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(R.string.goal_reached_message), style = MaterialTheme.typography.bodyMedium)
                }
            }
        } else {
            FinanceCard {
                Column(
                    Modifier.fillMaxWidth().padding(16.dp).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(requireNotNull(copy.sentence), style = MaterialTheme.typography.titleSmall)
                    copy.source?.let {
                        Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
            if (enteringFunds) {
                OutlinedTextField(
                    value = contribution,
                    onValueChange = {
                        contribution = AmountInput.sanitize(it)
                        saveFailed = false
                    },
                    modifier = Modifier.fillMaxWidth(),
                    label = { Text(stringResource(R.string.goal_contribution_amount)) },
                    suffix = { Text(Currency.getInstance(currencyCode).getSymbol(locale)) },
                    enabled = !saving,
                    singleLine = true,
                    isError = saveFailed,
                    supportingText = if (saveFailed) {
                        { Text(stringResource(R.string.goal_fund_error), Modifier.semantics { liveRegion = LiveRegionMode.Polite }) }
                    } else null,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = {
                        enteringFunds = false
                        contribution = ""
                        saveFailed = false
                    }, enabled = !saving) { Text(stringResource(R.string.cancel)) }
                    Button(
                        onClick = {
                            if (!saving) {
                                saving = true
                                onAddFunds(requireNotNull(amount)) { saved ->
                                    saving = false
                                    saveFailed = !saved
                                    if (saved) {
                                        contribution = ""
                                        enteringFunds = false
                                    }
                                }
                            }
                        },
                        enabled = amount != null && !saving,
                    ) { Text(stringResource(R.string.goal_confirm_contribution)) }
                }
            } else {
                Button(onClick = { enteringFunds = true }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.add_funds))
                }
            }
        }
    }
}

@Composable
private fun GoalValue(label: Int, value: String) {
    val title = stringResource(label)
    val caption = MaterialTheme.colorScheme.onSurfaceVariant
    val semantics = Modifier.fillMaxWidth().semantics(mergeDescendants = true) {}
    if (LocalDensity.current.fontScale >= 1.3f) {
        Column(semantics, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, color = caption)
            Text(value, fontWeight = FontWeight.SemiBold)
        }
    } else {
        Row(semantics, verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f).padding(end = 8.dp), color = caption)
            Text(value, Modifier.weight(1.25f), fontWeight = FontWeight.SemiBold, textAlign = TextAlign.End)
        }
    }
}

private data class ProjectionCopy(val short: String, val sentence: String?, val source: String? = null)

@Composable
private fun projectionCopy(projection: GoalProjection, currencyCode: String, currentYear: Int): ProjectionCopy {
    val locale = LocalConfiguration.current.locales[0]
    fun month(date: YearMonth, short: Boolean = false): String {
        val skeleton = if (date.year == currentYear) "" else "y"
        val pattern = DateFormat.getBestDateTimePattern(locale, skeleton + if (short) "MMM" else "MMMM")
        return date.format(DateTimeFormatter.ofPattern(pattern, locale))
    }
    fun whole(amount: BigDecimal) = formatWholeCurrency(amount, currencyCode, locale)
    val pace = whole(projection.monthlyPace)
    val copy = when (val state = projection.state) {
        GoalProjectionState.Reached -> ProjectionCopy(stringResource(R.string.goal_reached), null)
        is GoalProjectionState.Estimated -> ProjectionCopy(
            stringResource(R.string.goal_estimate_short, month(state.eta, true)),
            stringResource(R.string.goal_estimate_detail, month(state.eta)),
        )
        is GoalProjectionState.OnTrack -> ProjectionCopy(
            stringResource(R.string.goal_estimate_short, month(state.eta, true)),
            stringResource(R.string.goal_on_track, month(YearMonth.from(state.deadline))),
        )
        is GoalProjectionState.Behind -> ProjectionCopy(
            stringResource(R.string.goal_save_monthly_short, whole(state.required)),
            stringResource(R.string.goal_behind_detail, month(YearMonth.from(state.deadline)), whole(state.required), pace),
        )
        is GoalProjectionState.NeedsContribution -> {
            if (state.required != null && state.deadline != null) {
                ProjectionCopy(
                    stringResource(R.string.goal_save_monthly_short, whole(state.required)),
                    stringResource(R.string.goal_save_monthly_detail, whole(state.required), month(YearMonth.from(state.deadline))),
                )
            } else {
                ProjectionCopy(stringResource(R.string.goal_contribute_short), stringResource(R.string.goal_contribute_detail))
            }
        }
        is GoalProjectionState.Overdue -> state.eta?.let { eta ->
            ProjectionCopy(
                stringResource(R.string.goal_overdue_estimate_short, month(eta, true)),
                stringResource(R.string.goal_overdue_estimate_detail, month(eta)),
            )
        } ?: ProjectionCopy(stringResource(R.string.goal_overdue), stringResource(R.string.goal_overdue_detail))
    }
    val source = if (projection.monthlyPace.signum() <= 0 || projection.state == GoalProjectionState.Reached) null else when (projection.source) {
        GoalPaceSource.PLANNED -> if (projection.state is GoalProjectionState.Behind) {
            stringResource(R.string.goal_source_planned)
        } else stringResource(R.string.goal_source_planned_amount, pace)
        GoalPaceSource.RECENT -> if (projection.state is GoalProjectionState.Behind) {
            stringResource(R.string.goal_source_recent)
        } else stringResource(R.string.goal_source_recent_amount, pace)
    }
    return copy.copy(source = source)
}

private fun GoalProgress.fraction() = if (goal.targetAmount.signum() <= 0) 0f else {
    currentAmount.divide(goal.targetAmount, MathContext.DECIMAL64).coerceIn(BigDecimal.ZERO, BigDecimal.ONE).toFloat()
}
