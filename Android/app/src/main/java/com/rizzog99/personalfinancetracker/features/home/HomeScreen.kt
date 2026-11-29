package com.rizzog99.personalfinancetracker.features.home

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.background
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.VerticalDivider
import androidx.compose.material3.rememberModalBottomSheetState
import com.rizzog99.personalfinancetracker.domain.dashboard.CycleSummary
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.category.FinanceCategory
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import com.rizzog99.personalfinancetracker.domain.travel.FinanceTravel
import com.rizzog99.personalfinancetracker.features.travels.TravelBadge
import kotlinx.coroutines.flow.catch
import com.rizzog99.personalfinancetracker.features.categories.categoryColor
import com.rizzog99.personalfinancetracker.features.settings.rememberDailyReminderEnabler
import com.rizzog99.personalfinancetracker.ui.components.ErrorState
import com.rizzog99.personalfinancetracker.ui.components.FinanceCard
import com.rizzog99.personalfinancetracker.ui.components.LoadingState
import com.rizzog99.personalfinancetracker.ui.components.MainTopBar
import com.rizzog99.personalfinancetracker.ui.components.categoryIconFor
import com.rizzog99.personalfinancetracker.ui.formatters.formatSignedCurrency
import com.rizzog99.personalfinancetracker.ui.theme.LocalFinanceExtendedColors
import com.rizzog99.personalfinancetracker.ui.components.categoryDisplayName
import androidx.compose.ui.text.font.FontWeight
import java.time.LocalTime
import kotlinx.coroutines.launch

@Composable
fun HomeScreen(
    isDarkTheme: Boolean,
    onToggleTheme: () -> Unit,
    onViewActivity: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    val application = androidx.compose.ui.platform.LocalContext.current.applicationContext as PersonalFinanceApplication
    val viewModel: HomeViewModel = viewModel(
        factory = HomeViewModel.factory(
            transactionRepository = application.transactionRepository,
            preferencesRepository = application.preferencesRepository,
            categoryRepository = application.categoryRepository,
            recurrenceRules = application.recurrenceRepository.observeAll(),
        ),
    )
    val state by viewModel.uiState.collectAsState()
    // A Home left open over midnight or payday moves on when the user comes back.
    val lifecycleOwner = androidx.compose.ui.platform.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(lifecycleOwner, viewModel) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME) viewModel.refresh()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    val hideBalance by application.preferencesRepository.hideBalance.collectAsState(initial = false)
    val scope = rememberCoroutineScope()
    var forecastOpen by rememberSaveable { mutableStateOf(false) }
    // The shell's own breakpoint (PersonalFinanceNavHost): wide layouts open the forecast beside Home.
    val isWide = LocalConfiguration.current.screenWidthDp >= 840
    BackHandler(enabled = isWide && forecastOpen) { forecastOpen = false }

    // Same path as the Settings switch, so the prompt schedules at the stored time too.
    val setDailyReminderEnabled = rememberDailyReminderEnabler(application)
    val onSetDailyReminder: () -> Unit = { setDailyReminderEnabled(true) }

    Scaffold(
        topBar = {
            MainTopBar(
                title = stringResource(R.string.home_title),
                isDarkTheme = isDarkTheme,
                onToggleTheme = onToggleTheme,
                onOpenSettings = onOpenSettings,
                screenActions = {
                    IconButton(onClick = {
                        scope.launch { application.preferencesRepository.setHideBalance(!hideBalance) }
                    }) {
                        Icon(
                            imageVector = if (hideBalance) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility,
                            contentDescription = stringResource(if (hideBalance) R.string.show_balance else R.string.hide_balance),
                        )
                    }
                },
            )
        },
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) { innerPadding ->
        when {
            state.isLoading -> LoadingState(
                modifier = Modifier.padding(innerPadding).fillMaxSize(),
            )
            state.isError -> ErrorState(
                message = stringResource(R.string.error_state_message),
                onRetry = viewModel::retry,
                modifier = Modifier.padding(innerPadding).fillMaxSize(),
            )
            else -> {
                val content: @Composable (Modifier) -> Unit = { contentModifier ->
                    HomeContent(
                        state = state,
                        hideBalance = hideBalance,
                        onViewActivity = onViewActivity,
                        onSetDailyReminder = onSetDailyReminder,
                        onDismissPrompt = {
                            scope.launch { application.preferencesRepository.setPulsePromptDismissed(true) }
                        },
                        onOpenForecast = { forecastOpen = true },
                        modifier = contentModifier,
                    )
                }
                val summary = state.cycleSummary
                val today = state.today
                // Nothing left to forecast (e.g. the cycle's rows were deleted): close it.
                androidx.compose.runtime.LaunchedEffect(summary == null) { if (summary == null) forecastOpen = false }
                Row(Modifier.padding(innerPadding).fillMaxSize()) {
                    content(Modifier.weight(1f))
                    if (isWide && forecastOpen && summary != null && today != null) {
                        VerticalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                        CycleForecastPanel(summary, today, state.currencyCode, hideBalance, onClose = { forecastOpen = false })
                    }
                }
                if (!isWide && forecastOpen && summary != null && today != null) {
                    CycleForecastSheet(summary, today, state.currencyCode, hideBalance, onDismiss = { forecastOpen = false })
                }
            }
        }
    }
}

@Composable
private fun CycleForecastPanel(
    summary: CycleSummary,
    today: java.time.LocalDate,
    currencyCode: String,
    hideAmounts: Boolean,
    onClose: () -> Unit,
) {
    Column(Modifier.width(360.dp).fillMaxHeight()) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.this_cycle),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            IconButton(onClick = onClose) { Icon(Icons.Outlined.Close, contentDescription = stringResource(R.string.close)) }
        }
        CycleForecastDetail(
            summary, today, currencyCode, hideAmounts,
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp),
        )
    }
}

/** Full height, as iOS's `.large` detent: at half height the category list sat below the fold. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CycleForecastSheet(
    summary: CycleSummary,
    today: java.time.LocalDate,
    currencyCode: String,
    hideAmounts: Boolean,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.this_cycle),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.done)) }
        }
        CycleForecastDetail(
            summary, today, currencyCode, hideAmounts,
            modifier = Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp).padding(bottom = 24.dp),
        )
    }
}

@Composable
private fun HomeContent(
    state: HomeUiState,
    hideBalance: Boolean,
    onViewActivity: () -> Unit,
    onSetDailyReminder: () -> Unit,
    onDismissPrompt: () -> Unit,
    onOpenForecast: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val metrics = requireNotNull(state.metrics)
    val pulseMetrics = requireNotNull(state.pulseMetrics)
    val greeting = when (LocalTime.now().hour) {
        in 5..11 -> R.string.greeting_morning
        in 12..17 -> R.string.greeting_afternoon
        else -> R.string.greeting_evening
    }
    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(PaddingValues(horizontal = 20.dp, vertical = 16.dp)),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(
            text = stringResource(greeting),
            style = MaterialTheme.typography.bodyLarge,
        )
        SafeToSpendCard(
            safe = requireNotNull(state.safeToSpend),
            today = requireNotNull(state.today),
            bufferPercent = state.bufferPercent,
            currencyCode = state.currencyCode,
            hideAmounts = hideBalance,
            hasTransactions = state.hasTransactions,
        )
        state.cycleSummary?.let { summary ->
            ThisCycleCard(summary, state.currencyCode, hideBalance, onOpen = onOpenForecast)
        }
        FinancialPulseCard(
            metrics = pulseMetrics,
            dailyReminderEnabled = state.dailyReminderEnabled,
            pulsePromptDismissed = state.pulsePromptDismissed,
            onSetDailyReminder = onSetDailyReminder,
            onDismissPrompt = onDismissPrompt,
        )
        if (metrics.recentTransactions.isEmpty()) {
            EmptyDashboardCard(onViewActivity = onViewActivity)
        } else {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                    Text(
                        text = stringResource(R.string.recent_transactions).uppercase(),
                        style = MaterialTheme.typography.labelLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    TextButton(onClick = onViewActivity) { Text(stringResource(R.string.view_activity)) }
                }
                RecentTransactionsCard(
                    transactions = metrics.recentTransactions,
                    categories = state.categories,
                )
            }
        }
    }
}

@Composable
private fun EmptyDashboardCard(onViewActivity: () -> Unit) {
    FinanceCard {
        Column(
            modifier = Modifier.fillMaxWidth().padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = stringResource(R.string.empty_dashboard_title),
                style = MaterialTheme.typography.titleLarge,
                modifier = Modifier.semantics { heading() },
            )
            Text(stringResource(R.string.empty_dashboard_message), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Button(onClick = onViewActivity) { Text(stringResource(R.string.go_to_activity)) }
        }
    }
}

@Composable
private fun RecentTransactionsCard(
    transactions: List<FinanceTransaction>,
    categories: List<FinanceCategory>,
) {
    // Travel badges (#284) only need names: a failed read shows rows without them, never crashes (#133).
    val application = androidx.compose.ui.platform.LocalContext.current.applicationContext as PersonalFinanceApplication
    val travels by remember(application) {
        application.travelRepository.observeAll().catch { emit(emptyList()) }
    }.collectAsState(initial = emptyList())
    val travelsById = travels.associateBy { it.id }
    FinanceCard {
        Column(modifier = Modifier.fillMaxWidth().padding(20.dp)) {
            transactions.forEachIndexed { index, transaction ->
                if (index > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                val category = categories.firstOrNull { it.id == transaction.categoryId }
                RecentTransactionRow(transaction, category, transaction.travelId?.let(travelsById::get))
            }
        }
    }
}

@Composable
private fun RecentTransactionRow(transaction: FinanceTransaction, category: FinanceCategory?, travel: FinanceTravel? = null) {
    val isIncome = transaction.amount >= java.math.BigDecimal.ZERO
    val categoryColor = categoryColor(category?.colorToken ?: "categoryGray")
    val categoryIcon = categoryIconFor(category?.iconToken ?: "")
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(40.dp)
                .background(categoryColor.copy(alpha = 0.14f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = categoryIcon,
                contentDescription = null,
                tint = categoryColor,
                modifier = Modifier.size(24.dp),
            )
        }
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(transaction.note.ifBlank { categoryDisplayName(transaction.categoryLabel) }, style = MaterialTheme.typography.bodyLarge)
            Text(
                text = categoryDisplayName(transaction.categoryLabel),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            travel?.let { TravelBadge(it) }
        }
        Spacer(Modifier.width(12.dp))
        Text(
            text = formatSignedCurrency(transaction.amount, transaction.currencyCode),
            style = MaterialTheme.typography.titleSmall,
            color = if (isIncome) LocalFinanceExtendedColors.current.positive else LocalFinanceExtendedColors.current.negative,
        )
    }
}
