package com.rizzog99.personalfinancetracker.features.activity

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.core.content.FileProvider
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.ArrowDownward
import androidx.compose.material.icons.outlined.ArrowUpward
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.DocumentScanner
import androidx.compose.material.icons.outlined.Flight
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material.icons.outlined.Repeat
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DateRangePicker
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.SnackbarVisuals
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.material3.rememberDateRangePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.AccessibilityManager
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.graphics.vector.ImageVector
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.catch
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.compose.foundation.text.KeyboardOptions
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.domain.import.CategoryAutoMapper
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.category.FinanceCategory
import com.rizzog99.personalfinancetracker.domain.category.TransactionType
import com.rizzog99.personalfinancetracker.domain.money.AmountInput
import com.rizzog99.personalfinancetracker.domain.recurrence.NewRecurrenceRule
import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceFrequency
import com.rizzog99.personalfinancetracker.domain.receipt.ReceiptParser
import com.rizzog99.personalfinancetracker.domain.receipt.ReceiptScan
import com.rizzog99.personalfinancetracker.domain.receipt.ReceiptTextRecognizer
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import com.rizzog99.personalfinancetracker.domain.transaction.TransactionTypeFilter
import com.rizzog99.personalfinancetracker.domain.transaction.SearchDateRange
import com.rizzog99.personalfinancetracker.domain.transaction.TransactionFilters
import com.rizzog99.personalfinancetracker.features.categories.categoryColor
import com.rizzog99.personalfinancetracker.features.travels.TravelBadge
import com.rizzog99.personalfinancetracker.features.travels.TravelChoice
import com.rizzog99.personalfinancetracker.features.travels.TravelRow
import com.rizzog99.personalfinancetracker.features.travels.TravelSection
import com.rizzog99.personalfinancetracker.domain.travel.ActivityRow
import com.rizzog99.personalfinancetracker.domain.travel.FinanceTravel
import com.rizzog99.personalfinancetracker.domain.travel.groupActivityRows
import com.rizzog99.personalfinancetracker.ui.components.EmptyState
import com.rizzog99.personalfinancetracker.ui.components.categoryDisplayName
import com.rizzog99.personalfinancetracker.ui.components.categoryDisplayNames
import com.rizzog99.personalfinancetracker.domain.transaction.matchesCategorySearch
import com.rizzog99.personalfinancetracker.ui.components.ErrorState
import com.rizzog99.personalfinancetracker.ui.components.FinanceCard
import com.rizzog99.personalfinancetracker.ui.components.LoadingState
import com.rizzog99.personalfinancetracker.ui.components.LocalAppObscured
import com.rizzog99.personalfinancetracker.ui.components.ReleaseTextFocusWhileObscured
import com.rizzog99.personalfinancetracker.ui.components.coverWhenObscured
import com.rizzog99.personalfinancetracker.ui.components.MainTopBar
import com.rizzog99.personalfinancetracker.ui.components.categoryIconFor
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatSignedCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatTransactionDate
import com.rizzog99.personalfinancetracker.ui.formatters.formatTransactionTime
import com.rizzog99.personalfinancetracker.ui.theme.LocalFinanceExtendedColors
import java.math.BigDecimal
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.UUID
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ActivityScreen(
    isDarkTheme: Boolean,
    onToggleTheme: () -> Unit,
    onOpenSettings: () -> Unit = {},
    // A state the shell draws in its own Scaffold, when the shell has a floating +: Material lifts a
    // snackbar above a FAB only within one Scaffold, so a host of our own would put Undo under the + (#368).
    shellSnackbarHostState: SnackbarHostState? = null,
    /** Selection mode on or off (#285): the shell hides its bottom navigation and + meanwhile (D-04). */
    onSelectionModeChange: (Boolean) -> Unit = {},
    /**
     * The selection action bar, for the shell to draw in its own bottom-bar slot while selecting, or
     * `null` (#285). Same reason as [shellSnackbarHostState]: the shell's Undo snackbar is lifted above
     * a bottom bar only within one Scaffold, so a bar of our own would sit under it and lose its taps.
     */
    onSelectionBarChange: ((@Composable () -> Unit)?) -> Unit = {},
    /** Travels (#284): the ✈ action and a travel row. */
    onOpenTravels: () -> Unit = {},
    onOpenTravel: (String) -> Unit = {},
) {
    val application = LocalContext.current.applicationContext as PersonalFinanceApplication
    val viewModel: ActivityViewModel = viewModel(
        factory = ActivityViewModel.factory(
            transactionRepository = application.transactionRepository,
            categoryRepository = application.categoryRepository,
            recurrenceRepository = application.recurrenceRepository,
            travelRepository = application.travelRepository,
        ),
    )
    val state by viewModel.uiState.collectAsState()
    val categoryNames = categoryDisplayNames()
    LaunchedEffect(categoryNames) { viewModel.setCategoryNames(categoryNames) }
    val error by viewModel.error.collectAsState()
    val snackbarHostState = shellSnackbarHostState ?: remember { SnackbarHostState() }
    val accessibilityManager = LocalAccessibilityManager.current
    val scope = rememberCoroutineScope()
    val bulkUndo = rememberBulkUndoSlot()
    val bulkSheetState = remember { mutableStateOf<BulkSheet?>(null) }
    var bulkSheet by bulkSheetState
    val selectionBar: @Composable () -> Unit = remember(viewModel, snackbarHostState, bulkUndo) {
        {
            val current by viewModel.uiState.collectAsState()
            SelectionActionBar(
                enabled = current.checkedIds.orEmpty().isNotEmpty(),
                onDelete = { runBulkDelete(viewModel, snackbarHostState, bulkUndo, application, accessibilityManager) },
                onSheet = { bulkSheetState.value = it },
            )
        }
    }
    val barInShell = shellSnackbarHostState != null
    val selecting = state.checkedIds != null
    val publishBar by rememberUpdatedState(onSelectionBarChange)
    LaunchedEffect(selecting, barInShell) { if (barInShell) publishBar(if (selecting) selectionBar else null) }
    DisposableEffect(Unit) { onDispose { publishBar(null) } }
    var editingTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var isCreating by rememberSaveable { mutableStateOf(false) }
    var deletingTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var recurringDeletionTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var recurringEditTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var filtersVisible by remember { mutableStateOf(false) }
    Scaffold(
        topBar = {
            if (state.checkedIds != null) {
                SelectionTopBar(state, viewModel::exitSelection, viewModel::selectAllVisible, viewModel::deselectAll)
            } else {
                MainTopBar(
                    title = stringResource(R.string.tab_activity),
                    isDarkTheme = isDarkTheme,
                    onToggleTheme = onToggleTheme,
                    onOpenSettings = onOpenSettings,
                    screenActions = {
                        // iOS's Travels button in the Activity toolbar (`ActivityView.swift:83-90`, #284).
                        IconButton(onClick = onOpenTravels) {
                            Icon(Icons.Outlined.Flight, contentDescription = stringResource(R.string.travels_title))
                        }
                        IconButton(onClick = { filtersVisible = true }) {
                            Icon(Icons.Outlined.Tune, contentDescription = stringResource(R.string.filters))
                        }
                    },
                )
            }
        },
        bottomBar = { if (selecting && !barInShell) selectionBar() },
        // Two hosts on one state would draw every snackbar twice.
        snackbarHost = { if (shellSnackbarHostState == null) SnackbarHost(snackbarHostState) },
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) { innerPadding ->
        ActivityContent(
            state = state,
            error = error,
            onSearchChange = viewModel::updateSearch,
            onTypeFilterChange = viewModel::updateTypeFilter,
            onClearError = viewModel::clearError,
            onClearSearchAndFilters = viewModel::clearSearchAndFilters,
            onRetry = viewModel::retry,
            onAdd = { isCreating = true },
            onEdit = { editingTransaction = it },
            onDelete = {
                if (it.recurrenceRuleId == null) deletingTransaction = it else recurringDeletionTransaction = it
            },
            onStartSelection = { viewModel.startSelection(it.id) },
            onToggleSelection = { viewModel.toggleSelection(it.id) },
            onOpenTravel = onOpenTravel,
            onEnterSelection = viewModel::enterSelection,
            modifier = Modifier.padding(innerPadding),
        )
    }

    BulkSelectionEffects(
        state = state,
        viewModel = viewModel,
        snackbarHostState = snackbarHostState,
        undoSlot = bulkUndo,
        sheet = bulkSheet,
        onSheetChange = { bulkSheet = it },
        onSelectionModeChange = onSelectionModeChange,
        application = application,
    )

    if (filtersVisible) {
        ActivityFiltersSheet(
            filters = state.filters,
            categoryLabels = state.filterCategoryLabels,
            transactions = state.allTransactions,
            searchText = state.searchText,
            onDismiss = { filtersVisible = false },
            onClear = {
                viewModel.clearFilters()
                filtersVisible = false
            },
            onApply = {
                viewModel.updateFilters(it)
                filtersVisible = false
            },
        )
    }

    if (isCreating || editingTransaction != null) {
        TransactionEditorSheet(
            editingTransaction = editingTransaction,
            categories = state.categories,
            receiptMappingRepository = application.receiptMappingRepository,
            travelChoice = TravelChoice(state.travels, onCreate = viewModel::addTravel),
            onDismiss = {
                isCreating = false
                editingTransaction = null
            },
            onSave = { transaction, recurrenceRule, receiptMerchant ->
                if (editingTransaction?.recurrenceRuleId != null) {
                    recurringEditTransaction = transaction
                } else {
                    val wasEditing = editingTransaction != null
                    scope.launch {
                        bulkUndo.drop()
                        val saved = recurrenceRule?.let { viewModel.createRecurringTransaction(it) } ?: viewModel.save(transaction)
                        if (saved) {
                            if (receiptMerchant != null && transaction.categoryId != null) {
                                application.receiptMappingRepository.remember(receiptMerchant, transaction.categoryId)
                            }
                            isCreating = false
                            editingTransaction = null
                            snackbarHostState.showSnackbar(
                                message = if (wasEditing) {
                                    application.getString(R.string.transaction_updated)
                                } else {
                                    application.getString(R.string.transaction_added)
                                },
                            )
                        }
                    }
                }
            },
        )
    }

    recurringEditTransaction?.let { transaction ->
        RecurringEditDialog(
            onDismiss = { recurringEditTransaction = null },
            onEditThisOnly = {
                recurringEditTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.save(transaction)) {
                        isCreating = false
                        editingTransaction = null
                        snackbarHostState.showSnackbar(
                            message = application.getString(R.string.transaction_updated),
                        )
                    }
                }
            },
            onEditThisAndFuture = {
                recurringEditTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.updateThisAndFuture(transaction)) {
                        isCreating = false
                        editingTransaction = null
                        snackbarHostState.showSnackbar(application.getString(R.string.transaction_updated))
                    }
                }
            },
        )
    }

    deletingTransaction?.let { transaction ->
        DeleteTransactionDialog(
            onDismiss = { deletingTransaction = null },
            onConfirm = {
                deletingTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.delete(transaction)) {
                        showUndoDeletion(snackbarHostState, viewModel, transaction, application, accessibilityManager)
                    }
                }
            },
        )
    }

    recurringDeletionTransaction?.let { transaction ->
        RecurringDeleteDialog(
            onDismiss = { recurringDeletionTransaction = null },
            onDeleteThisOnly = {
                recurringDeletionTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.delete(transaction)) {
                        showUndoDeletion(snackbarHostState, viewModel, transaction, application, accessibilityManager)
                    }
                }
            },
            onDeleteThisAndFuture = {
                recurringDeletionTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    viewModel.deleteThisAndFuture(transaction)
                }
            },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ActivityTwoPaneScreen(
    isDarkTheme: Boolean,
    onToggleTheme: () -> Unit,
    onOpenSettings: () -> Unit = {},
    onSelectionModeChange: (Boolean) -> Unit = {},
    onOpenTravels: () -> Unit = {},
    onOpenTravel: (String) -> Unit = {},
) {
    val application = LocalContext.current.applicationContext as PersonalFinanceApplication
    val viewModel: ActivityViewModel = viewModel(
        factory = ActivityViewModel.factory(
            transactionRepository = application.transactionRepository,
            categoryRepository = application.categoryRepository,
            recurrenceRepository = application.recurrenceRepository,
            travelRepository = application.travelRepository,
        ),
    )
    val state by viewModel.uiState.collectAsState()
    val categoryNames = categoryDisplayNames()
    LaunchedEffect(categoryNames) { viewModel.setCategoryNames(categoryNames) }
    val error by viewModel.error.collectAsState()
    val snackbarHostState = remember { SnackbarHostState() }
    val accessibilityManager = LocalAccessibilityManager.current
    val scope = rememberCoroutineScope()
    var selectedId by rememberSaveable { mutableStateOf<String?>(null) }
    val selected = selectedId?.let { id -> state.allTransactions.firstOrNull { it.id == id } }
    var deletingTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var recurringDeletionTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var recurringEditTransaction by remember { mutableStateOf<FinanceTransaction?>(null) }
    var filtersVisible by remember { mutableStateOf(false) }
    val bulkUndo = rememberBulkUndoSlot()
    var bulkSheet by remember { mutableStateOf<BulkSheet?>(null) }
    val savedMessage = stringResource(R.string.transaction_saved)
    val updatedMessage = stringResource(R.string.transaction_updated)
    val addedMessage = stringResource(R.string.transaction_added)

    Scaffold(
        topBar = {
            if (state.checkedIds != null) {
                SelectionTopBar(state, viewModel::exitSelection, viewModel::selectAllVisible, viewModel::deselectAll)
            } else {
                MainTopBar(
                    title = stringResource(R.string.tab_activity),
                    isDarkTheme = isDarkTheme,
                    onToggleTheme = onToggleTheme,
                    onOpenSettings = onOpenSettings,
                    screenActions = {
                        // iOS's Travels button in the Activity toolbar (`ActivityView.swift:83-90`, #284).
                        IconButton(onClick = onOpenTravels) {
                            Icon(Icons.Outlined.Flight, contentDescription = stringResource(R.string.travels_title))
                        }
                        IconButton(onClick = { filtersVisible = true }) {
                            Icon(Icons.Outlined.Tune, contentDescription = stringResource(R.string.filters))
                        }
                    },
                )
            }
        },
        bottomBar = {
            if (state.checkedIds != null) {
                SelectionActionBar(
                    enabled = state.checkedIds.orEmpty().isNotEmpty(),
                    onDelete = { runBulkDelete(viewModel, snackbarHostState, bulkUndo, application, accessibilityManager) },
                    onSheet = { bulkSheet = it },
                )
            }
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) { innerPadding ->
        Row(modifier = Modifier.fillMaxSize().padding(innerPadding)) {
            // Left pane: transaction list
            ActivityContent(
                state = state,
                error = error,
                onSearchChange = viewModel::updateSearch,
                onTypeFilterChange = viewModel::updateTypeFilter,
                onClearError = viewModel::clearError,
                onClearSearchAndFilters = viewModel::clearSearchAndFilters,
                onRetry = viewModel::retry,
                onAdd = { selectedId = null },
                onEdit = { selectedId = it.id },
                onDelete = {
                    if (it.recurrenceRuleId == null) deletingTransaction = it else recurringDeletionTransaction = it
                },
                onStartSelection = { viewModel.startSelection(it.id) },
                onToggleSelection = { viewModel.toggleSelection(it.id) },
                onOpenTravel = onOpenTravel,
                onEnterSelection = viewModel::enterSelection,
                modifier = Modifier.weight(1f),
            )

            // Right pane: transaction editor
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .background(MaterialTheme.colorScheme.surface)
            ) {
                TransactionEditorContent(
                    editingTransaction = selected,
                    categories = state.categories,
                    receiptMappingRepository = application.receiptMappingRepository,
                    travelChoice = TravelChoice(state.travels, onCreate = viewModel::addTravel),
                    onDismiss = { selectedId = null },
                    onSave = { transaction, recurrenceRule, receiptMerchant ->
                        if (selected?.recurrenceRuleId != null) {
                            recurringEditTransaction = transaction
                        } else {
                            val wasEditing = selected != null
                            scope.launch {
                                bulkUndo.drop()
                                val saved = recurrenceRule?.let { viewModel.createRecurringTransaction(it) } ?: viewModel.save(transaction)
                                if (saved) {
                                    if (receiptMerchant != null && transaction.categoryId != null) {
                                        application.receiptMappingRepository.remember(receiptMerchant, transaction.categoryId)
                                    }
                                    selectedId = null
                                    snackbarHostState.showSnackbar(
                                        message = if (wasEditing) updatedMessage else addedMessage,
                                    )
                                }
                            }
                        }
                    },
                )
            }
        }
    }

    if (filtersVisible) {
        ActivityFiltersSheet(
            filters = state.filters,
            categoryLabels = state.filterCategoryLabels,
            transactions = state.allTransactions,
            searchText = state.searchText,
            onDismiss = { filtersVisible = false },
            onClear = {
                viewModel.clearFilters()
                filtersVisible = false
            },
            onApply = {
                viewModel.updateFilters(it)
                filtersVisible = false
            },
        )
    }

    recurringEditTransaction?.let { transaction ->
        RecurringEditDialog(
            onDismiss = { recurringEditTransaction = null },
            onEditThisOnly = {
                recurringEditTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.save(transaction)) {
                        selectedId = null
                        snackbarHostState.showSnackbar(message = updatedMessage)
                    }
                }
            },
            onEditThisAndFuture = {
                recurringEditTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.updateThisAndFuture(transaction)) {
                        selectedId = null
                        snackbarHostState.showSnackbar(updatedMessage)
                    }
                }
            },
        )
    }

    deletingTransaction?.let { transaction ->
        DeleteTransactionDialog(
            onDismiss = { deletingTransaction = null },
            onConfirm = {
                deletingTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.delete(transaction)) {
                        selectedId = null
                        showUndoDeletion(snackbarHostState, viewModel, transaction, application, accessibilityManager)
                    }
                }
            },
        )
    }

    recurringDeletionTransaction?.let { transaction ->
        RecurringDeleteDialog(
            onDismiss = { recurringDeletionTransaction = null },
            onDeleteThisOnly = {
                recurringDeletionTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    if (viewModel.delete(transaction)) {
                        selectedId = null
                        showUndoDeletion(snackbarHostState, viewModel, transaction, application, accessibilityManager)
                    }
                }
            },
            onDeleteThisAndFuture = {
                recurringDeletionTransaction = null
                scope.launch {
                    bulkUndo.drop()
                    viewModel.deleteThisAndFuture(transaction)
                }
            },
        )
    }

    BulkSelectionEffects(
        state = state,
        viewModel = viewModel,
        snackbarHostState = snackbarHostState,
        undoSlot = bulkUndo,
        sheet = bulkSheet,
        onSheetChange = { bulkSheet = it },
        onSelectionModeChange = onSelectionModeChange,
        application = application,
    )
}

/**
 * The list body, including the loading / error / first-run-empty / no-results branch below.
 *
 * `internal` rather than `private` so the #111 state tests can host **this** composable — the one
 * that ships — with fabricated `ActivityUiState` values, instead of a copy of its `when` that could
 * drift from it. The branch order is the thing worth protecting: resolving `allTransactions
 * .isEmpty()` before `isError` is exactly the #133 defect, and only a test that renders this
 * composable can catch that reordering.
 */
@Composable
internal fun ActivityContent(
    state: ActivityUiState,
    @StringRes error: Int?,
    onSearchChange: (String) -> Unit,
    onTypeFilterChange: (TransactionTypeFilter) -> Unit,
    onClearError: () -> Unit,
    onClearSearchAndFilters: () -> Unit,
    onRetry: () -> Unit,
    onAdd: () -> Unit,
    onEdit: (FinanceTransaction) -> Unit,
    onDelete: (FinanceTransaction) -> Unit,
    modifier: Modifier = Modifier,
    onStartSelection: (FinanceTransaction) -> Unit = {},
    onToggleSelection: (FinanceTransaction) -> Unit = {},
    onOpenTravel: (String) -> Unit = {},
    onEnterSelection: () -> Unit = {},
) {
    LazyColumn(
        modifier = modifier,
        contentPadding = PaddingValues(start = 16.dp, top = 12.dp, end = 16.dp, bottom = 112.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // No in-content "Activity" heading — the top bar's own title already says it, per design.
        item {
            TextField(
                value = state.searchText,
                onValueChange = onSearchChange,
                // Its only label is the placeholder, gone once a query is typed, and on the wide
                // two-pane layout it is not the only text field on screen.
                modifier = Modifier.fillMaxWidth().testTag(ACTIVITY_SEARCH_TAG),
                placeholder = { Text(stringResource(R.string.search_transactions)) },
                leadingIcon = { Icon(Icons.Outlined.Search, contentDescription = null) },
                singleLine = true,
                shape = RoundedCornerShape(28.dp),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    disabledContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    focusedIndicatorColor = Color.Transparent,
                    unfocusedIndicatorColor = Color.Transparent,
                    disabledIndicatorColor = Color.Transparent,
                ),
            )
        }
        item {
            TransactionTypeFilters(
                selected = state.filters.type,
                onSelected = onTypeFilterChange,
            )
        }
        // Suppressed while the whole read has failed: the two channels are independent — the banner
        // reports a failed *write* (or a failed category seed), `state.isError` a failed *read* —
        // and a store broken enough to fail both would otherwise stack a Dismiss banner on top of
        // the full-screen Retry state, offering two different recoveries for one problem. The
        // full-screen state wins because it is the one with a working next action.
        if (error != null && !state.isError) {
            item {
                FinanceCard {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        // A resource id, not the throwable's text (#135). Dismiss rather than
                        // Retry is deliberate: the failed write's operand is not retained past the
                        // call, so there is nothing a Retry button could re-run — see #135's D-02.
                        Text(stringResource(error), modifier = Modifier.weight(1f))
                        TextButton(onClick = onClearError) { Text(stringResource(R.string.dismiss)) }
                    }
                }
            }
        }
        if (state.visibleTransactions.isNotEmpty()) {
            item { ActivitySummary(transactions = state.visibleTransactions) }
        }
        when {
            // Order matters. `isError` is checked before `allTransactions.isEmpty()` because a
            // failed read also leaves the list empty — resolving them the other way round is
            // exactly the defect in #133: onboarding copy shown for a ledger that is still intact.
            state.isLoading -> item {
                LoadingState(modifier = Modifier.padding(vertical = 56.dp))
            }
            state.isError -> item {
                ErrorState(
                    message = stringResource(R.string.error_state_message),
                    onRetry = onRetry,
                    modifier = Modifier.padding(vertical = 56.dp),
                )
            }
            state.allTransactions.isEmpty() -> item {
                EmptyStateWithAction(onAdd = onAdd)
            }
            state.visibleTransactions.isEmpty() -> item {
                NoResultsState(onClear = onClearSearchAndFilters)
            }
            else -> {
                // Already date-descending from the DAO, so grouping by date preserves order —
                // no re-sort needed, and each date is contiguous. One LazyColumn item per day
                // (header + its rows together) so the design's tight, flat row rhythm isn't
                // pulled apart by the outer list's 12dp inter-item spacing.
                val today = LocalDate.now()
                val yesterday = today.minusDays(1)
                // Travels arrive collapsed from the view model (#284). Hand-built states (the #111 state
                // tests) carry none, so the plain list is grouped here.
                val days = state.activityDays.ifEmpty { groupActivityRows(state.visibleTransactions, emptyList(), ZoneId.systemDefault()) }
                val travelsById = state.travels.associateBy { it.id }
                days.forEach { (date, rows) ->
                    item(key = "day-$date") {
                        Column {
                            Text(
                                text = when (date) {
                                    today -> stringResource(R.string.date_group_today)
                                    yesterday -> stringResource(R.string.date_group_yesterday)
                                    else -> formatTransactionDate(rows.first().anchor)
                                },
                                style = MaterialTheme.typography.labelLarge,
                                color = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.padding(bottom = 4.dp),
                            )
                            rows.forEach { row ->
                                when (row) {
                                    is ActivityRow.Travel -> TravelRow(
                                        summary = row.summary,
                                        onClick = { onOpenTravel(row.summary.id) },
                                        // Every row enters selection on a long press; the trip then expands.
                                        onLongClick = onEnterSelection,
                                    )
                                    is ActivityRow.Transaction -> {
                                        val transaction = row.transaction
                                        TransactionRow(
                                            transaction = transaction,
                                            categories = state.categories,
                                            onEdit = { onEdit(transaction) },
                                            onDelete = { onDelete(transaction) },
                                            checked = state.checkedIds?.let { transaction.id in it },
                                            onStartSelection = { onStartSelection(transaction) },
                                            onToggle = { onToggleSelection(transaction) },
                                            travel = transaction.travelId?.let(travelsById::get),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ActivitySummary(transactions: List<FinanceTransaction>) {
    val totals = calculateActivitySummaryTotals(transactions)
    val currencyCode = transactions.first().currencyCode
    val useVerticalCards = LocalDensity.current.fontScale >= 1.3f

    if (useVerticalCards) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ActivitySummaryCards(
                income = totals.income,
                expenses = totals.expenses,
                currencyCode = currencyCode,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            ActivitySummaryCards(
                income = totals.income,
                expenses = totals.expenses,
                currencyCode = currencyCode,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun ActivitySummaryCards(
    income: BigDecimal,
    expenses: BigDecimal,
    currencyCode: String,
    modifier: Modifier,
) {
    ActivitySummaryAmount(
        modifier = modifier,
        label = stringResource(R.string.filter_income),
        value = formatSignedCurrency(income, currencyCode),
        color = LocalFinanceExtendedColors.current.positive,
        containerColor = LocalFinanceExtendedColors.current.positiveContainer,
    )
    ActivitySummaryAmount(
        modifier = modifier,
        label = stringResource(R.string.filter_expense),
        value = if (expenses.signum() == 0) {
            formatCurrency(BigDecimal.ZERO, currencyCode)
        } else {
            formatSignedCurrency(expenses.negate(), currencyCode)
        },
        color = LocalFinanceExtendedColors.current.negative,
        containerColor = LocalFinanceExtendedColors.current.negativeContainer,
        valueColor = if (expenses.signum() == 0) MaterialTheme.colorScheme.onSurfaceVariant else LocalFinanceExtendedColors.current.negative,
    )
}

@Composable
private fun ActivitySummaryAmount(
    label: String,
    value: String,
    color: Color,
    containerColor: Color,
    valueColor: Color = color,
    modifier: Modifier = Modifier,
) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier = modifier
            .background(containerColor, shape)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(
                imageVector = if (label == stringResource(R.string.filter_income)) Icons.Outlined.ArrowDownward else Icons.Outlined.ArrowUpward,
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(16.dp),
            )
            Text(label, style = MaterialTheme.typography.labelMedium, color = color)
        }
        Text(
            text = value,
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            color = valueColor,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TransactionTypeFilters(
    selected: TransactionTypeFilter,
    onSelected: (TransactionTypeFilter) -> Unit,
) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf(
            TransactionTypeFilter.ALL to R.string.filter_all,
            TransactionTypeFilter.INCOME to R.string.filter_income,
            TransactionTypeFilter.EXPENSE to R.string.filter_expense,
        ).forEach { (filter, labelRes) ->
            FilterChip(
                selected = selected == filter,
                onClick = { onSelected(filter) },
                label = { Text(stringResource(labelRes)) },
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun ActivityFiltersSheet(
    filters: TransactionFilters,
    categoryLabels: List<String>,
    transactions: List<FinanceTransaction>,
    searchText: String,
    onDismiss: () -> Unit,
    onClear: () -> Unit,
    onApply: (TransactionFilters) -> Unit,
) {
    var selectedCategory by remember(filters) { mutableStateOf(filters.category) }
    var selectedDateRange by remember(filters) { mutableStateOf(filters.dateRange) }
    var minimum by remember(filters) { mutableStateOf(filters.amountMin?.toPlainString().orEmpty()) }
    var maximum by remember(filters) { mutableStateOf(filters.amountMax?.toPlainString().orEmpty()) }
    var recurringOnly by remember(filters) { mutableStateOf(filters.recurringOnly) }
    var customDateRangeVisible by remember { mutableStateOf(false) }
    var categorySelectionCleared by remember(filters) { mutableStateOf(false) }
    val amountRange = validateActivityAmountRange(minimum, maximum)
    val zoneId = remember { ZoneId.systemDefault() }
    val draft = resolveActivityFilterDraft(
        transactions = transactions,
        searchText = searchText,
        appliedFilters = filters,
        selectedCategory = selectedCategory,
        selectedDateRange = selectedDateRange,
        amountRange = amountRange,
        recurringOnly = recurringOnly,
        zoneId = zoneId,
        categoryNames = categoryDisplayNames(),
    )
    val stagedCategoryLabels = draft?.categoryLabels ?: categoryLabels
    val categoryWasInvalidated = draft?.categoryWasInvalidated == true

    LaunchedEffect(categoryWasInvalidated) {
        if (categoryWasInvalidated) {
            selectedCategory = null
            categorySelectionCleared = true
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        ReleaseTextFocusWhileObscured()
        Column(
            modifier = Modifier.fillMaxWidth().coverWhenObscured().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = stringResource(R.string.filters),
                style = MaterialTheme.typography.headlineSmall,
                modifier = Modifier.semantics { heading() },
            )
            Text(stringResource(R.string.date_range), style = MaterialTheme.typography.titleMedium)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(
                    null to R.string.filter_any_date,
                    SearchDateRange.ThisMonth to R.string.filter_this_month,
                    SearchDateRange.Last3Months to R.string.filter_last_three_months,
                    SearchDateRange.ThisYear to R.string.filter_this_year,
                ).forEach { (range, label) ->
                    FilterChip(
                        selected = selectedDateRange == range,
                        onClick = { selectedDateRange = range },
                        label = { Text(stringResource(label)) },
                    )
                }
                FilterChip(
                    selected = selectedDateRange is SearchDateRange.Custom,
                    onClick = { customDateRangeVisible = true },
                    label = { Text(stringResource(R.string.filter_custom)) },
                )
            }
            Text(stringResource(R.string.amount_range), style = MaterialTheme.typography.titleMedium)
            OutlinedTextField(
                value = minimum,
                onValueChange = { minimum = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.minimum_amount)) },
                isError = amountRange.minimumHasError,
                supportingText = {
                    if (amountRange.minimumHasError) Text(stringResource(R.string.invalid_amount_range))
                },
                singleLine = true,
            )
            OutlinedTextField(
                value = maximum,
                onValueChange = { maximum = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.maximum_amount)) },
                isError = amountRange.maximumHasError,
                supportingText = {
                    if (amountRange.maximumHasError) Text(stringResource(R.string.invalid_amount_range))
                },
                singleLine = true,
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                Checkbox(checked = recurringOnly, onCheckedChange = { recurringOnly = it })
                Text(stringResource(R.string.recurring_only))
            }
            Text(stringResource(R.string.categories), style = MaterialTheme.typography.titleMedium)
            if (filters.type == TransactionTypeFilter.ALL) {
                Text(
                    text = stringResource(R.string.choose_type_for_categories),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            } else {
                if (categorySelectionCleared) {
                    Text(
                        text = stringResource(R.string.filter_category_cleared),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                listOf<String?>(null).plus(stagedCategoryLabels).forEach { categoryLabel ->
                    val selected = selectedCategory == categoryLabel
                    val label = categoryLabel?.let { categoryDisplayName(it) } ?: stringResource(R.string.filter_any_category)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .selectable(
                                selected = selected,
                                onClick = {
                                    selectedCategory = categoryLabel
                                    categorySelectionCleared = false
                                },
                                role = Role.RadioButton,
                            ),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(selected = selected, onClick = null)
                        Text(label)
                    }
                }
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = onClear) { Text(stringResource(R.string.clear_filters)) }
                Spacer(Modifier.width(8.dp))
                Button(
                    onClick = {
                        draft?.let { onApply(it.filters) }
                    },
                    enabled = draft != null && !categoryWasInvalidated,
                ) { Text(stringResource(R.string.apply_filters)) }
            }
        }
    }

    if (customDateRangeVisible) {
        CustomDateRangePickerDialog(
            selectedDateRange = selectedDateRange as? SearchDateRange.Custom,
            onDismiss = { customDateRangeVisible = false },
            onApply = {
                selectedDateRange = it
                customDateRangeVisible = false
            },
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CustomDateRangePickerDialog(
    selectedDateRange: SearchDateRange.Custom?,
    onDismiss: () -> Unit,
    onApply: (SearchDateRange.Custom) -> Unit,
) {
    val today = LocalDate.now()
    val defaultStart = selectedDateRange?.from ?: today.minusMonths(1)
    val defaultEnd = selectedDateRange?.to ?: today
    val pickerState = rememberDateRangePickerState(
        initialSelectedStartDateMillis = defaultStart.toUtcStartOfDayMillis(),
        initialSelectedEndDateMillis = defaultEnd.toUtcStartOfDayMillis(),
    )
    val selectedStart = pickerState.selectedStartDateMillis
    val selectedEnd = pickerState.selectedEndDateMillis

    DatePickerDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.coverWhenObscured(),
        confirmButton = {
            TextButton(
                enabled = selectedStart != null && selectedEnd != null,
                onClick = {
                    onApply(
                        SearchDateRange.Custom(
                            from = selectedStart!!.toUtcLocalDate(),
                            to = selectedEnd!!.toUtcLocalDate(),
                        ),
                    )
                },
            ) { Text(stringResource(R.string.apply_filters)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    ) {
        DateRangePicker(
            state = pickerState,
            title = { Text(stringResource(R.string.custom_date_range)) },
            showModeToggle = false,
        )
    }
}

private fun LocalDate.toUtcStartOfDayMillis(): Long = atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()

private fun Long.toUtcLocalDate(): LocalDate = Instant.ofEpochMilli(this).atZone(ZoneOffset.UTC).toLocalDate()

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
internal fun TransactionRow(
    transaction: FinanceTransaction,
    categories: List<FinanceCategory>,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    /** Off in the Insights drill-down (#303): it edits only, with no swipe-delete and no selection (D-07). */
    swipeToDelete: Boolean = true,
    selectable: Boolean = true,
    /** `null` outside selection mode (#285); otherwise whether this row is selected. */
    checked: Boolean? = null,
    onStartSelection: () -> Unit = {},
    onToggle: () -> Unit = {},
    /** The travel this row belongs to (#284): its icon and name join the category line. */
    travel: FinanceTravel? = null,
) {
    // Outside selection a tap edits and a long press starts selecting (iOS 0.4 s long press,
    // `ActivityListSections.swift:216-222`). Inside it the whole row is one checkbox, so TalkBack
    // reads its state with the rest of the row; iOS adds `isSelected` for the same reason (`:206-209`).
    val interaction = if (checked == null && !selectable) {
        Modifier.clickable(role = Role.Button, onClick = onEdit)
    } else if (checked == null) {
        Modifier.combinedClickable(
            role = Role.Button,
            onClick = onEdit,
            onLongClick = onStartSelection,
            onLongClickLabel = stringResource(R.string.select_transaction),
        )
    } else {
        Modifier.toggleable(value = checked, role = Role.Checkbox, onValueChange = { onToggle() })
    }
    val selectionBox: @Composable () -> Unit = {
        if (checked != null) Checkbox(checked = checked, onCheckedChange = null)
    }
    val amountColor = if (transaction.amount < BigDecimal.ZERO) {
        LocalFinanceExtendedColors.current.negative
    } else {
        LocalFinanceExtendedColors.current.positive
    }
    val largeText = LocalDensity.current.fontScale >= 1.3f

    // categoryId is a row's foreign key, not an icon/color token — resolve the actual
    // category first, matching the pattern used by Budgets/CategorySettings.
    val category = categories.firstOrNull { it.id == transaction.categoryId }
    val categoryColor = categoryColor(category?.colorToken ?: "categoryGray")
    val categoryIcon = categoryIconFor(category?.iconToken ?: "")

    val isRecurring = transaction.recurrenceRuleId != null

    // Swipe-left-to-delete is the Android convention (Gmail, Files, most list apps) where iOS
    // uses a swipe-revealed action button. confirmValueChange always returns false so the row
    // springs back to Settled after every swipe — onDelete() opens the existing confirm dialog
    // (a plain confirm, or the recurring this/this-and-future choice), and the row actually
    // leaves the list only once that confirms and the transaction is gone from state; if the
    // user cancels, the row is simply back where it started.
    val dismissState = rememberSwipeToDismissBoxState(
        confirmValueChange = { value ->
            if (value == SwipeToDismissBoxValue.EndToStart) onDelete()
            false
        },
    )

    SwipeToDismissBox(
        state = dismissState,
        enableDismissFromStartToEnd = false,
        // No swipe-to-delete while selecting, as on iOS: the action bar's Delete is the only one.
        enableDismissFromEndToStart = checked == null && swipeToDelete,
        backgroundContent = {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(MaterialTheme.colorScheme.errorContainer)
                    .padding(horizontal = 20.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                Icon(
                    Icons.Outlined.Delete,
                    contentDescription = stringResource(R.string.delete_transaction),
                    tint = MaterialTheme.colorScheme.onErrorContainer,
                )
            }
        },
    ) {
        // Rows sit flat on the screen background (no per-row card) with a date-section header
        // above them, matching the design — so the subtitle only needs the time, not the date.
        if (largeText) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(MaterialTheme.colorScheme.surface)
                    .then(interaction)
                    .padding(vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    selectionBox()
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
                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(transaction.note.ifBlank { categoryDisplayName(transaction.categoryLabel) })
                            if (isRecurring) {
                                Icon(
                                    Icons.Outlined.Repeat,
                                    contentDescription = stringResource(R.string.recurring_badge),
                                    modifier = Modifier.size(14.dp),
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                        Text(
                            text = "${categoryDisplayName(transaction.categoryLabel)} · ${formatTransactionTime(transaction.timestamp)}",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        travel?.let { TravelBadge(it) }
                    }
                    Spacer(Modifier.width(12.dp))
                    Text(
                        text = formatSignedCurrency(transaction.amount, transaction.currencyCode),
                        style = MaterialTheme.typography.titleMedium,
                        color = amountColor,
                    )
                }
            }
        } else {
            ListItem(
                modifier = Modifier
                    .fillMaxWidth()
                    .then(interaction),
                // Opaque, not transparent: this sits directly above the swipe-reveal's red
                // delete background in the same Box, so it must fully occlude it when settled.
                colors = androidx.compose.material3.ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.surface),
                leadingContent = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        selectionBox()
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
                    }
                },
                headlineContent = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(transaction.note.ifBlank { categoryDisplayName(transaction.categoryLabel) })
                        if (isRecurring) {
                            Icon(
                                Icons.Outlined.Repeat,
                                contentDescription = stringResource(R.string.recurring_badge),
                                modifier = Modifier.size(14.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                },
                supportingContent = {
                    Column {
                        Text("${categoryDisplayName(transaction.categoryLabel)} · ${formatTransactionTime(transaction.timestamp)}")
                        travel?.let { TravelBadge(it) }
                    }
                },
                trailingContent = {
                    Text(
                        text = formatSignedCurrency(transaction.amount, transaction.currencyCode),
                        style = MaterialTheme.typography.titleMedium,
                        color = amountColor,
                    )
                },
            )
        }
    }
}

/**
 * The ledger is genuinely empty — a first run (#111 AC-02).
 *
 * Both this and [NoResultsState] now render through the shared [EmptyState] rather than repeating
 * its column. They keep their own copy and their own button emphasis, which is the whole
 * distinction: this one says the ledger is empty and offers to start it; the other says the *query*
 * is empty and offers to widen it. Sharing the primitive is what puts the production screens on the
 * same component the #111 tests exercise; sharing the copy would undo AC-02 and AC-03.
 */
@Composable
private fun EmptyStateWithAction(onAdd: () -> Unit) {
    EmptyState(
        title = stringResource(R.string.empty_state_title),
        message = stringResource(R.string.empty_state_message),
        modifier = Modifier.padding(vertical = 56.dp),
        action = { Button(onClick = onAdd) { Text(stringResource(R.string.add_transaction)) } },
    )
}

/** Data exists, the query matched none of it (#111 AC-03). */
@Composable
private fun NoResultsState(onClear: () -> Unit) {
    EmptyState(
        title = stringResource(R.string.no_matching_transactions),
        message = stringResource(R.string.no_matching_transactions_message),
        modifier = Modifier.padding(vertical = 56.dp),
        action = {
            OutlinedButton(onClick = onClear) {
                Text(stringResource(R.string.clear_search_and_filters))
            }
        },
    )
}

/** Modal presentation for phones: slides up as a full-height bottom sheet. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TransactionEditorSheet(
    editingTransaction: FinanceTransaction?,
    categories: List<FinanceCategory>,
    receiptMappingRepository: com.rizzog99.personalfinancetracker.data.repository.ReceiptMappingRepository,
    onDismiss: () -> Unit,
    onSave: (FinanceTransaction, NewRecurrenceRule?, String?) -> Unit,
    ruleCadence: String? = null,
    presetRepeats: Boolean = false,
    travelChoice: TravelChoice? = null,
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        TransactionEditorContent(
            editingTransaction = editingTransaction,
            categories = categories,
            receiptMappingRepository = receiptMappingRepository,
            onDismiss = onDismiss,
            onSave = onSave,
            modifier = Modifier.fillMaxHeight(0.9f).coverWhenObscured(),
            ruleCadence = ruleCadence,
            presetRepeats = presetRepeats,
            travelChoice = travelChoice,
        )
    }
}

/** The editor itself, with no sheet/dialog chrome — for embedding directly in a layout (the
 * tablet two-pane layout's always-visible right pane). Use [TransactionEditorSheet] for the
 * modal phone presentation.
 *
 * [ruleCadence] non-null = rule-edit mode (#294, iOS `TransactionFormView.swift:180-190, 253-259`):
 * [editingTransaction] holds the rule's template, and cadence and start date are read-only —
 * changing the start would shift every future occurrence. Internal for the capture matrix. */
@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
internal fun TransactionEditorContent(
    editingTransaction: FinanceTransaction?,
    categories: List<FinanceCategory>,
    receiptMappingRepository: com.rizzog99.personalfinancetracker.data.repository.ReceiptMappingRepository,
    onDismiss: () -> Unit,
    onSave: (FinanceTransaction, NewRecurrenceRule?, String?) -> Unit,
    modifier: Modifier = Modifier,
    ruleCadence: String? = null,
    presetRepeats: Boolean = false,
    /** The "Part of a trip?" section (#284); `null` hides it (the Recurring rules editor). */
    travelChoice: TravelChoice? = null,
) {
    var selectedTravelId by rememberSaveable(editingTransaction, travelChoice?.presetId) {
        mutableStateOf(editingTransaction?.travelId ?: travelChoice?.presetId)
    }
    // Collected here rather than threaded through TransactionEditorSheet: only the receipt path
    // needs it, and every caller of the sheet would otherwise have to carry it.
    val app = LocalContext.current.applicationContext as PersonalFinanceApplication
    val conceptPairings by app.receiptCategoryMapRepository.pairings.collectAsState(initial = emptyMap())
    // Same reasoning: only Transfer needs goals (#300). A failed read just offers no goals.
    val goals by remember(app) { app.goalRepository.observeAll().catch { emit(emptyList()) } }
        .collectAsState(initial = emptyList())
    // iOS stores no type: any goal-linked row opens as Transfer (b649dff `EditAddTransactionViewModel.swift:493`, `:505`).
    var isTransfer by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction?.goalId != null) }
    var selectedGoalId by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction?.goalId) }
    val selectedGoal = goals.firstOrNull { it.id == selectedGoalId }
    var amountText by rememberSaveable(editingTransaction) {
        mutableStateOf(editingTransaction?.amount?.abs()?.toPlainString().orEmpty())
    }
    var note by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction?.note.orEmpty()) }
    var chosenType by rememberSaveable(editingTransaction) { mutableStateOf<TransactionType?>(null) }
    var chosenCategoryId by rememberSaveable(editingTransaction) { mutableStateOf<String?>(null) }
    // An unknown category must not turn an income into an expense on save (#294).
    val selectedType = chosenType ?: categories.firstOrNull { it.id == editingTransaction?.categoryId }?.type
        ?: if ((editingTransaction?.amount?.signum() ?: 0) > 0) TransactionType.INCOME else TransactionType.EXPENSE
    var categoryPickerVisible by remember { mutableStateOf(false) }
    var repeats by rememberSaveable(editingTransaction, presetRepeats) { mutableStateOf(presetRepeats) }
    var recurrenceFrequency by rememberSaveable(editingTransaction) { mutableStateOf(RecurrenceFrequency.MONTHLY) }
    var recurrenceInterval by rememberSaveable(editingTransaction) { mutableStateOf(1) }
    var categoryTouched by rememberSaveable(editingTransaction) { mutableStateOf(false) }
    var receiptStatus by rememberSaveable(editingTransaction) { mutableStateOf<Int?>(null) }
    var receiptMerchant by rememberSaveable(editingTransaction) { mutableStateOf<String?>(null) }
    var isReceiptScanning by remember { mutableStateOf(false) }
    val editorScroll = rememberScrollState()
    LaunchedEffect(isReceiptScanning, receiptStatus) {
        if (isReceiptScanning || receiptStatus != null) editorScroll.scrollTo(0)
    }
    var amountEdited by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction != null) }
    var noteEdited by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction != null) }
    var receiptTotalCandidates by rememberSaveable(editingTransaction) { mutableStateOf<List<BigDecimal>>(emptyList()) }
    var timestamp by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction?.timestamp ?: Instant.now()) }
    var dateEdited by rememberSaveable(editingTransaction) { mutableStateOf(editingTransaction != null) }
    var datePickerVisible by remember { mutableStateOf(false) }
    val focusManager = LocalFocusManager.current
    val matchingCategories = categories.filter { it.type == selectedType }
    val preferredCategoryId = chosenCategoryId ?: editingTransaction?.categoryId?.takeIf { chosenType == null }
    val selectedCategory = matchingCategories.firstOrNull { it.id == preferredCategoryId } ?: matchingCategories.firstOrNull()
    val selectedCategoryId = selectedCategory?.id
    var isAmountFocused by remember { mutableStateOf(false) }
    // #319: the field that had focus when the app left or locked, given back on the return — as
    // frozen iOS's form does (`TransactionFormView.swift:460-490` at `b649dfff`).
    val amountFocus = remember { FocusRequester() }
    val noteFocus = remember { FocusRequester() }
    var isNoteFocused by remember { mutableStateOf(false) }
    var focusToRestore by remember { mutableStateOf<FocusRequester?>(null) }
    ReleaseTextFocusWhileObscured(
        beforeRelease = {
            focusToRestore = when {
                isAmountFocused -> amountFocus
                isNoteFocused -> noteFocus
                else -> focusToRestore
            }
        },
    )
    // Straight from snapshot state, not from recomposition: this sheet may recompose before the
    // shell does, and a stale "not obscured" gave focus back to a field that was leaving. Only once
    // this window has window focus again, too: restarting input while the lock window is still going
    // away hit Compose 1.6's `textFieldValue!!` in CursorAnchorInfoController (#319).
    val obscured = LocalAppObscured.current
    val windowInfo = LocalWindowInfo.current
    val keyboard = LocalSoftwareKeyboardController.current
    LaunchedEffect(obscured, windowInfo) {
        snapshotFlow { Triple(obscured(), windowInfo.isWindowFocused, focusToRestore) }
            .collect { (isObscured, windowFocused, field) ->
                if (!isObscured && windowFocused && field != null) {
                    focusToRestore = null
                    runCatching { field.requestFocus() }
                    // A programmatic focus does not raise the keyboard; iOS gives it back with the field.
                    // One frame later, once the field's input session has started — sooner is ignored.
                    withFrameNanos {}
                    keyboard?.show()
                }
            }
    }
    val amount = AmountInput.parse(amountText)
    val displayedAmountText = when {
        amountText.isBlank() || isAmountFocused -> amountText
        amount != null -> AmountInput.formattedDisplay(amount)
        else -> amountText
    }
    val canSave = !isReceiptScanning && amount != null && amount > BigDecimal.ZERO &&
        (if (isTransfer) selectedGoal != null else selectedCategory != null)
    val applyReceiptScan: suspend (ReceiptScan) -> Unit = { scan ->
        val mappedCategoryId = if (!categoryTouched && !isTransfer) {
            scan.merchant?.let { receiptMappingRepository.categoryIdFor(it) }
        } else {
            null
        }
        if (!amountEdited) amountText = scan.total?.toPlainString().orEmpty()
        receiptTotalCandidates = if (amountEdited) emptyList() else scan.totalCandidates
        if (!dateEdited) {
            val zone = ZoneId.systemDefault()
            timestamp = scan.date?.atTime(LocalTime.now(zone))?.atZone(zone)?.toInstant() ?: Instant.now()
        }
        if (!noteEdited) note = scan.merchant.orEmpty()
        receiptMerchant = scan.merchant
        // A scan never turns a transfer into something else (iOS `:309`, `:320`).
        if (!categoryTouched && !isTransfer) {
            val inferredCategory = categories.firstOrNull { it.id == mappedCategoryId }
                ?: inferReceiptCategory(scan, categories, selectedType, conceptPairings)
            if (inferredCategory != null) {
                chosenType = inferredCategory.type
                chosenCategoryId = inferredCategory.id
            }
        }
        receiptStatus = when {
            receiptTotalCandidates.isNotEmpty() -> R.string.receipt_total_ambiguous
            !amountEdited && scan.total == null -> R.string.receipt_amount_unreadable
            scan.dateWasClamped && !dateEdited -> R.string.receipt_date_clamped
            else -> R.string.receipt_review_before_saving
        }
    }
    val submitTransaction: () -> Unit = {
        // A transfer is negative, has no category, and is labelled by its goal (iOS `buildInput`, `:389-407`).
        val goal = if (isTransfer) requireNotNull(selectedGoal) else null
        val category = if (goal == null) requireNotNull(selectedCategory) else null
        val signedAmount = if (category?.type == TransactionType.INCOME) amount!! else amount!!.negate()
        val transaction = FinanceTransaction(
            id = editingTransaction?.id ?: UUID.randomUUID().toString(),
            timestamp = timestamp,
            amount = signedAmount,
            note = note.trim(),
            categoryLabel = goal?.let { "→ ${it.name}" } ?: category!!.name,
            categoryId = category?.id,
            currencyCode = category?.currencyCode ?: editingTransaction?.currencyCode ?: "EUR",
            goalId = goal?.id,
            recurrenceRuleId = editingTransaction?.recurrenceRuleId,
            travelId = if (travelChoice != null) selectedTravelId else editingTransaction?.travelId,
        )
        onSave(
            transaction,
            if (repeats) {
                NewRecurrenceRule(
                    frequency = recurrenceFrequency,
                    interval = recurrenceInterval,
                    startDate = transaction.timestamp,
                    amount = transaction.amount,
                    note = transaction.note,
                    categoryLabel = transaction.categoryLabel,
                    categoryId = transaction.categoryId,
                    currencyCode = transaction.currencyCode,
                    goalId = transaction.goalId,
                )
            } else {
                null
            },
            receiptMerchant,
        )
    }
    Scaffold(
        modifier = modifier.fillMaxSize(),
        topBar = {
            val editorTitle = stringResource(
                when {
                    ruleCadence != null -> R.string.edit_recurring
                    editingTransaction == null -> R.string.add_transaction
                    else -> R.string.edit_transaction
                },
            )
            val largeText = LocalDensity.current.fontScale >= 1.5f
            Column(modifier = Modifier.background(MaterialTheme.colorScheme.surface)) {
                TopAppBar(
                    title = {
                        if (!largeText) Text(editorTitle, modifier = Modifier.semantics { heading() })
                    },
                    navigationIcon = {
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Outlined.Close, contentDescription = stringResource(R.string.dismiss))
                        }
                    },
                    actions = {
                        if (editingTransaction == null) {
                            ReceiptCaptureAction(
                                isScanning = isReceiptScanning,
                                onScanningChanged = { isReceiptScanning = it },
                                onScan = applyReceiptScan,
                                onFailure = {
                                    if (!amountEdited) amountText = ""
                                    if (!noteEdited) note = ""
                                    if (!dateEdited) timestamp = Instant.now()
                                    receiptMerchant = null
                                    receiptTotalCandidates = emptyList()
                                    receiptStatus = R.string.receipt_unreadable
                                },
                            )
                        }
                        IconButton(onClick = submitTransaction, enabled = canSave) {
                            Icon(
                                imageVector = Icons.Outlined.Check,
                                contentDescription = stringResource(if (editingTransaction == null) R.string.add_transaction else R.string.save),
                            )
                        }
                    },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.surface),
                )
                if (largeText) {
                    Text(
                        text = editorTitle,
                        style = MaterialTheme.typography.titleLarge,
                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp).semantics { heading() },
                    )
                }
            }
        },
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .fillMaxHeight()
                .padding(innerPadding)
                .verticalScroll(editorScroll)
                .padding(horizontal = 24.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            val displayedReceiptStatus = if (isReceiptScanning) R.string.receipt_scanning else receiptStatus
            displayedReceiptStatus?.let { status ->
                FinanceCard {
                    Text(
                        text = stringResource(status),
                        modifier = Modifier.padding(12.dp).semantics { liveRegion = LiveRegionMode.Polite },
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            if (!isReceiptScanning && receiptTotalCandidates.isNotEmpty()) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    receiptTotalCandidates.forEach { candidate ->
                        FilterChip(
                            selected = false,
                            onClick = {
                                amountText = candidate.toPlainString()
                                amountEdited = true
                                receiptTotalCandidates = emptyList()
                                receiptStatus = R.string.receipt_review_before_saving
                            },
                            label = { Text(formatCurrency(candidate, "EUR")) },
                        )
                    }
                }
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(156.dp)
                    .background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(36.dp)),
            ) {
                Text(
                    text = "€",
                    style = MaterialTheme.typography.displaySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier
                        .align(Alignment.CenterStart)
                        .padding(start = 28.dp),
                )
                BasicTextField(
                    value = displayedAmountText,
                    onValueChange = {
                        amountText = AmountInput.sanitize(it)
                        amountEdited = true
                        if (receiptTotalCandidates.isNotEmpty()) {
                            receiptTotalCandidates = emptyList()
                            receiptStatus = R.string.receipt_review_before_saving
                        }
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .align(Alignment.Center)
                        .padding(horizontal = 72.dp)
                        .focusRequester(amountFocus)
                        .onFocusChanged { focusState ->
                            isAmountFocused = focusState.isFocused
                            // Leaving the app is not finishing the field: a half-typed "12," survives it.
                            if (!focusState.isFocused && focusToRestore == null &&
                                amountText.isNotBlank() && AmountInput.parse(amountText) == null
                            ) {
                                amountText = ""
                            }
                        },
                    textStyle = MaterialTheme.typography.displayLarge.copy(
                        color = MaterialTheme.colorScheme.onSurface,
                        textAlign = TextAlign.Center,
                        fontFamily = FontFamily.Monospace,
                    ),
                    keyboardOptions = KeyboardOptions(
                        keyboardType = KeyboardType.Decimal,
                        imeAction = ImeAction.Done,
                    ),
                    keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                    singleLine = true,
                    decorationBox = { innerTextField ->
                        Box(modifier = Modifier.fillMaxWidth()) {
                            if (displayedAmountText.isBlank()) {
                                Text(
                                    text = "0",
                                    style = MaterialTheme.typography.displayLarge,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    textAlign = TextAlign.Center,
                                    modifier = Modifier.fillMaxWidth(),
                                )
                            }
                            innerTextField()
                        }
                    },
                )
            }
            val typeOptions: @Composable (Modifier) -> Unit = { optionModifier ->
                // Only a real change of type clears the picks, as iOS's `onChange` (`TransactionFormView.swift:169-172`).
                listOf(TransactionType.INCOME to R.string.filter_income, TransactionType.EXPENSE to R.string.filter_expense)
                    .forEach { (type, label) ->
                        TransactionTypeOption(
                            label = stringResource(label),
                            selected = !isTransfer && selectedType == type,
                            onClick = {
                                focusManager.clearFocus()
                                if (isTransfer || selectedType != type) {
                                    isTransfer = false
                                    selectedGoalId = null
                                    chosenType = type
                                    chosenCategoryId = null
                                    categoryTouched = true
                                }
                            },
                            modifier = optionModifier,
                        )
                    }
                // Needs a goal to move money into; never hidden while it is the current type (iOS `:206-214`).
                if (goals.isNotEmpty() || isTransfer) {
                    TransactionTypeOption(
                        label = stringResource(R.string.transaction_type_transfer),
                        selected = isTransfer,
                        onClick = {
                            focusManager.clearFocus()
                            if (!isTransfer) {
                                isTransfer = true
                                selectedGoalId = null // D-04: no goal until the user picks one, as on iOS.
                                categoryTouched = true
                            }
                        },
                        modifier = optionModifier,
                    )
                }
            }
            val typeBar = Modifier
                .fillMaxWidth()
                .background(MaterialTheme.colorScheme.surfaceVariant, RoundedCornerShape(28.dp))
                .padding(4.dp)
            // ponytail: a fixed 1.5× threshold; three labels side by side break mid-word above it
            // ("Expens/es", "Trasferi/mento" at 2.0×). Measure the labels if a locale needs it lower.
            if (LocalDensity.current.fontScale >= 1.5f) {
                Column(typeBar, verticalArrangement = Arrangement.spacedBy(4.dp)) { typeOptions(Modifier.fillMaxWidth()) }
            } else {
                Row(typeBar, horizontalArrangement = Arrangement.spacedBy(4.dp)) { typeOptions(Modifier.weight(1f)) }
            }
            if (isTransfer) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = stringResource(R.string.transaction_goal_header),
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        goals.forEach { goal ->
                            PickerTile(
                                icon = categoryIconFor(goal.iconToken),
                                label = goal.name,
                                selected = goal.id == selectedGoalId,
                                onClick = {
                                    focusManager.clearFocus()
                                    selectedGoalId = goal.id
                                },
                            )
                        }
                    }
                }
            } else {
                Box {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = stringResource(R.string.categories),
                            style = MaterialTheme.typography.titleMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            inlineCategories(matchingCategories, selectedCategoryId).forEach { category ->
                                CategoryPickerTile(
                                    category = category,
                                    selected = category.id == selectedCategoryId,
                                    onClick = {
                                        focusManager.clearFocus()
                                        chosenCategoryId = category.id
                                        categoryTouched = true
                                    },
                                )
                            }
                            if (matchingCategories.size > MAX_INLINE_CATEGORIES) {
                                MoreCategoriesTile(onClick = {
                                    focusManager.clearFocus()
                                    categoryPickerVisible = true
                                })
                            }
                        }
                    }
                }
            }
            OutlinedTextField(
                value = note,
                onValueChange = {
                    note = it
                    noteEdited = true
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(noteFocus)
                    .onFocusChanged { isNoteFocused = it.isFocused },
                label = { Text(stringResource(R.string.note)) },
                supportingText = { Text(stringResource(R.string.note_optional)) },
            )
            if (ruleCadence != null) {
                // Plain text, not a disabled control: TalkBack would announce it as unavailable.
                Text(stringResource(R.string.recurring_frequency, ruleCadence), style = MaterialTheme.typography.bodyLarge)
                Text(stringResource(R.string.recurring_starts, formatTransactionDate(timestamp)), style = MaterialTheme.typography.bodyLarge)
            } else {
                OutlinedButton(
                    onClick = {
                        focusManager.clearFocus()
                        datePickerVisible = true
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text("${stringResource(R.string.transaction_date)}: ${formatTransactionDate(timestamp)}")
                }
            }
            if (editingTransaction == null) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(stringResource(R.string.repeat_transaction), style = MaterialTheme.typography.titleMedium)
                        Text(
                            stringResource(R.string.repeat_transaction_detail),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Switch(
                        checked = repeats,
                        onCheckedChange = { repeats = it },
                    )
                }
                if (repeats) {
                    Text(
                        stringResource(R.string.repeats_every),
                        style = MaterialTheme.typography.titleSmall,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        OutlinedButton(
                            onClick = { recurrenceInterval = (recurrenceInterval - 1).coerceAtLeast(1) },
                            enabled = recurrenceInterval > 1,
                        ) {
                            Icon(Icons.Outlined.Remove, contentDescription = stringResource(R.string.decrease_interval))
                        }
                        Text(
                            text = recurrenceInterval.toString(),
                            style = MaterialTheme.typography.titleMedium,
                        )
                        OutlinedButton(
                            onClick = { recurrenceInterval += 1 },
                            enabled = recurrenceInterval < recurrenceFrequency.maxInterval,
                        ) {
                            Icon(Icons.Outlined.Add, contentDescription = stringResource(R.string.increase_interval))
                        }
                        Spacer(Modifier.weight(1f))
                    }
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        RecurrenceFrequency.entries.forEach { frequency ->
                            FilterChip(
                                selected = recurrenceFrequency == frequency,
                                onClick = {
                                    recurrenceFrequency = frequency
                                    recurrenceInterval = recurrenceInterval.coerceAtMost(frequency.maxInterval)
                                },
                                label = {
                                    Text(
                                        stringResource(
                                            when (frequency) {
                                                RecurrenceFrequency.WEEKLY -> R.string.recurrence_weekly
                                                RecurrenceFrequency.MONTHLY -> R.string.recurrence_monthly
                                                RecurrenceFrequency.YEARLY -> R.string.recurrence_yearly
                                            },
                                        ),
                                    )
                                },
                            )
                        }
                    }
                }
            }
            // Optional, and last, as on iOS: a travel tags an ordinary expense. Never on a goal
            // transfer (#284; iOS hides it for `.transfer`), nor on a recurring rule's template.
            if (travelChoice != null && !isTransfer && ruleCadence == null) {
                TravelSection(
                    choice = travelChoice,
                    selectedId = selectedTravelId,
                    onSelect = { selectedTravelId = it },
                )
            }
        }
    }

    if (datePickerVisible) {
        val selectedDate = timestamp.atZone(ZoneId.systemDefault()).toLocalDate()
        val datePickerState = androidx.compose.material3.rememberDatePickerState(
            initialSelectedDateMillis = selectedDate.toUtcStartOfDayMillis(),
        )
        DatePickerDialog(
            onDismissRequest = { datePickerVisible = false },
            modifier = Modifier.coverWhenObscured(),
            confirmButton = {
                TextButton(
                    enabled = datePickerState.selectedDateMillis != null,
                    onClick = {
                        val date = datePickerState.selectedDateMillis!!.toUtcLocalDate()
                        timestamp = date.atTime(LocalTime.now()).atZone(ZoneId.systemDefault()).toInstant()
                        dateEdited = true
                        datePickerVisible = false
                    },
                ) { Text(stringResource(R.string.done)) }
            },
            dismissButton = { TextButton(onClick = { datePickerVisible = false }) { Text(stringResource(R.string.cancel)) } },
        ) {
            androidx.compose.material3.DatePicker(state = datePickerState)
        }
    }

    if (categoryPickerVisible) {
        CategoryPickerSheet(
            categories = matchingCategories,
            selectedCategoryId = selectedCategoryId,
            onDismiss = { categoryPickerVisible = false },
            onCategorySelected = { category ->
                focusManager.clearFocus()
                chosenCategoryId = category.id
                categoryTouched = true
                categoryPickerVisible = false
            },
        )
    }
}

@Composable
private fun TransactionTypeOption(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    TextButton(
        onClick = onClick,
        modifier = modifier
            .background(
                if (selected) MaterialTheme.colorScheme.surface else Color.Transparent,
                RoundedCornerShape(24.dp),
            )
            // Shown only as a fill otherwise: TalkBack would not say which type is current. A radio, not a
            // Tab: one choice among three, and the shell's tabs stay the only selected Tab on screen.
            .semantics {
                this.selected = selected
                role = Role.RadioButton
            },
    ) {
        Text(label, color = MaterialTheme.colorScheme.onSurface)
    }
}

@Composable
private fun CategoryPickerTile(
    category: FinanceCategory,
    selected: Boolean,
    onClick: () -> Unit,
    fillAvailableWidth: Boolean = false,
) = PickerTile(
    icon = categoryIconFor(category.iconToken),
    label = categoryDisplayName(category.name),
    selected = selected,
    onClick = onClick,
    fillAvailableWidth = fillAvailableWidth,
)

/** A category or goal choice: one radio tile whose selection TalkBack announces. */
@Composable
private fun PickerTile(
    icon: ImageVector,
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    fillAvailableWidth: Boolean = false,
) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier = Modifier
            // Grows with large text, so "Emergency fund" is not cut to "Emerge" at 2.0× (#300); unchanged at 1.0×.
            .then(if (fillAvailableWidth) Modifier.fillMaxWidth() else Modifier.width(108.dp * LocalDensity.current.fontScale.coerceAtLeast(1f)))
            .heightIn(min = 88.dp)
            .background(
                if (selected) MaterialTheme.colorScheme.primary.copy(alpha = 0.14f) else Color.Transparent,
                shape,
            )
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                shape = shape,
            )
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
        )
        Text(
            text = label,
            style = MaterialTheme.typography.labelMedium,
            textAlign = TextAlign.Center,
            maxLines = 2,
        )
    }
}

private const val MAX_INLINE_CATEGORIES = 5

private fun inlineCategories(
    categories: List<FinanceCategory>,
    selectedCategoryId: String?,
): List<FinanceCategory> {
    val topCategories = categories.take(MAX_INLINE_CATEGORIES)
    val selectedCategory = categories.firstOrNull { it.id == selectedCategoryId }
    return if (selectedCategory != null && selectedCategory !in topCategories) {
        topCategories + selectedCategory
    } else {
        topCategories
    }
}

@Composable
private fun MoreCategoriesTile(onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier = Modifier
            .width(108.dp)
            .height(88.dp)
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
    ) {
        Icon(
            imageVector = Icons.Outlined.MoreHoriz,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = stringResource(R.string.more_categories),
            style = MaterialTheme.typography.labelMedium,
            textAlign = TextAlign.Center,
            maxLines = 2,
        )
    }
}

/** Bulk Category (#285) reuses the Add flow's picker, as iOS's `BulkCategoryPickerSheet` does. */
@Composable
internal fun BulkCategoryPicker(categories: List<FinanceCategory>, onDismiss: () -> Unit, onSelected: (FinanceCategory) -> Unit) =
    CategoryPickerSheet(categories = categories, selectedCategoryId = null, onDismiss = onDismiss, onCategorySelected = onSelected)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CategoryPickerSheet(
    categories: List<FinanceCategory>,
    selectedCategoryId: String?,
    onDismiss: () -> Unit,
    onCategorySelected: (FinanceCategory) -> Unit,
) {
    var searchQuery by remember { mutableStateOf("") }
    val categoryNames = categoryDisplayNames()
    val filteredCategories = categories.filter { category ->
        category.name.matchesCategorySearch(searchQuery, categoryNames)
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        ReleaseTextFocusWhileObscured()
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .coverWhenObscured()
                .fillMaxHeight(0.9f)
                .padding(horizontal = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(R.string.select_category),
                    style = MaterialTheme.typography.headlineSmall,
                    modifier = Modifier.weight(1f).semantics { heading() },
                )
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
            }
            OutlinedTextField(
                value = searchQuery,
                onValueChange = { searchQuery = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.search_categories)) },
                singleLine = true,
            )
            if (filteredCategories.isEmpty()) {
                Text(
                    text = stringResource(R.string.no_matching_categories),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
            } else {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(minSize = 104.dp),
                    modifier = Modifier.weight(1f),
                    contentPadding = PaddingValues(bottom = 24.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    items(filteredCategories, key = { category -> category.id }) { category ->
                        CategoryPickerTile(
                            category = category,
                            selected = category.id == selectedCategoryId,
                            onClick = { onCategorySelected(category) },
                            fillAvailableWidth = true,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ReceiptCaptureAction(
    isScanning: Boolean,
    onScanningChanged: (Boolean) -> Unit,
    onScan: suspend (ReceiptScan) -> Unit,
    onFailure: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    val currentOnScan by rememberUpdatedState(onScan)
    val currentOnFailure by rememberUpdatedState(onFailure)
    var sourcePickerVisible by remember { mutableStateOf(false) }
    var pendingCameraName by rememberSaveable { mutableStateOf<String?>(null) }
    val captureDirectory = File(context.cacheDir, "receipt-capture")
    val scanReceiptLabel = stringResource(R.string.scan_receipt)
    val privacyDetail = stringResource(R.string.receipt_privacy_detail)
    val takePhotoLabel = stringResource(R.string.take_photo)
    val choosePhotoLabel = stringResource(R.string.choose_photo)

    fun cameraUri(file: File): Uri =
        FileProvider.getUriForFile(context, "${context.packageName}.receipt-files", file)

    fun recognize(uri: Uri, temporaryFile: File? = null) {
        scope.launch(Dispatchers.Main, start = CoroutineStart.UNDISPATCHED) {
            onScanningChanged(true)
            try {
                val document = ReceiptTextRecognizer.recognize(context, uri)
                if (document.lines.isEmpty()) currentOnFailure() else currentOnScan(ReceiptParser.parse(document))
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                currentOnFailure()
            } finally {
                temporaryFile?.delete()
                onScanningChanged(false)
            }
        }
    }

    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) recognize(uri)
    }
    val cameraCapture = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { success ->
        val file = pendingCameraName?.let { File(captureDirectory, it) }
        pendingCameraName = null
        if (success && file != null) {
            recognize(cameraUri(file), file)
        } else {
            file?.delete()
        }
    }

    IconButton(
        onClick = {
            focusManager.clearFocus()
            sourcePickerVisible = true
        },
        enabled = !isScanning,
    ) {
        Icon(
            imageVector = Icons.Outlined.DocumentScanner,
            contentDescription = scanReceiptLabel,
        )
    }

    if (sourcePickerVisible) {
        AlertDialog(
            onDismissRequest = { sourcePickerVisible = false },
            modifier = Modifier.coverWhenObscured(),
            title = { Text(scanReceiptLabel) },
            text = { Text(privacyDetail) },
            confirmButton = {
                TextButton(
                    onClick = {
                        sourcePickerVisible = false
                        val file = File(captureDirectory, "${UUID.randomUUID()}.jpg")
                        try {
                            captureDirectory.mkdirs()
                            pendingCameraName = file.name
                            cameraCapture.launch(cameraUri(file))
                        } catch (_: Exception) {
                            pendingCameraName = null
                            file.delete()
                            currentOnFailure()
                        }
                    },
                ) { Text(takePhotoLabel) }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        sourcePickerVisible = false
                        try {
                            photoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        } catch (_: Exception) {
                            currentOnFailure()
                        }
                    },
                ) { Text(choosePhotoLabel) }
            },
        )
    }
}

/**
 * Merchant substring -> a keyword the synonym table already knows. Deliberately small: a merchant
 * directory is out of scope, this only bridges a brand name to a generic concept.
 */
private val receiptMerchantKeywords: List<Pair<String, String>> = listOf(
    "supermerc" to "spesa", "market" to "spesa", "alimentari" to "spesa", "conad" to "spesa",
    "coop" to "spesa", "lidl" to "spesa", "esselunga" to "spesa", "carrefour" to "spesa",
    "farmacia" to "farmacia", "pharma" to "farmacia",
    "eni" to "benzina", "q8" to "benzina", "ip " to "benzina", "fuel" to "benzina",
    "benzina" to "benzina", "esso" to "benzina", "tamoil" to "benzina",
    "bar" to "bar", "caffe" to "caffe", "coffee" to "coffee",
    "gelateria" to "bar", "pasticceria" to "bar",
    "ristor" to "ristorante", "pizzeria" to "ristorante", "trattoria" to "ristorante",
    "palestra" to "palestra", "hotel" to "hotel",
)

/**
 * Asks the user's own concept pairing from Scan Categories first — the only tier that cannot be
 * wrong about what they meant — and only then matches the keyword against category *names* through
 * the shared synonym table. Name matching alone can never reach a category the user invented or
 * renamed, which is exactly why the pairing exists.
 *
 * Falls back to the first category of the right kind so a required field is never left empty.
 */
private fun inferReceiptCategory(
    scan: ReceiptScan,
    categories: List<FinanceCategory>,
    transactionType: TransactionType,
    conceptPairings: Map<String, String>,
): FinanceCategory? {
    val pool = categories.filter { it.type == transactionType }
    // Padded so a trailing-space keyword like "ip " still matches a merchant that ends with it.
    val merchant = " " + scan.merchant.orEmpty().lowercase() + " "
    val keyword = receiptMerchantKeywords.firstOrNull { merchant.contains(it.first) }?.second
    if (keyword != null) {
        CategoryAutoMapper.bestMatch(keyword, pool, conceptPairings)?.let { return it }
    }
    return pool.firstOrNull()
}

@Composable
private fun DeleteTransactionDialog(onDismiss: () -> Unit, onConfirm: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.coverWhenObscured(),
        title = { Text(stringResource(R.string.delete_transaction_confirmation_title)) },
        text = { Text(stringResource(R.string.delete_transaction_confirmation_message)) },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
        confirmButton = {
            TextButton(onClick = onConfirm) { Text(stringResource(R.string.delete_transaction)) }
        },
    )
}

@Composable
private fun RecurringDeleteDialog(
    onDismiss: () -> Unit,
    onDeleteThisOnly: () -> Unit,
    onDeleteThisAndFuture: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.coverWhenObscured(),
        title = { Text(stringResource(R.string.recurring_delete_title)) },
        text = { Text(stringResource(R.string.recurring_delete_message)) },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End) {
                TextButton(onClick = onDeleteThisOnly) { Text(stringResource(R.string.delete_this_transaction)) }
                TextButton(onClick = onDeleteThisAndFuture) { Text(stringResource(R.string.delete_this_and_future)) }
            }
        },
    )
}

@Composable
internal fun RecurringEditDialog(
    onDismiss: () -> Unit,
    onEditThisOnly: () -> Unit,
    onEditThisAndFuture: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.coverWhenObscured(),
        title = { Text(stringResource(R.string.recurring_edit_title)) },
        text = { Text(stringResource(R.string.recurring_edit_message)) },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End) {
                TextButton(onClick = onEditThisOnly) { Text(stringResource(R.string.edit_this_transaction)) }
                TextButton(onClick = onEditThisAndFuture) { Text(stringResource(R.string.edit_this_and_future)) }
            }
        },
    )
}

/** Frozen iOS commits a delete 5 s after its Undo banner shows (`TransactionListViewModel.swift:548`). */
internal const val UNDO_WINDOW_MILLIS = 5_000L

internal const val ACTIVITY_SEARCH_TAG = "activitySearch"

internal const val BULK_ACTION_BAR_TAG = "bulkActionBar"

internal const val BULK_INPUT_TAG = "bulkInput"

private class UndoVisuals(override val message: String, override val actionLabel: String) : SnackbarVisuals {
    override val withDismissAction = false
    override val duration = SnackbarDuration.Indefinite
}

/**
 * Every Activity delete's "Transaction deleted · Undo" (#376). Material only offers 4 s or 10 s, so
 * the 5 s window is timed here, from when **this** snackbar shows: a delete queued behind another
 * Undo still gets its full window. Android's accessibility timeout ("Time to take action", TalkBack
 * below API 29) extends it, as it does Material's own durations (D-01).
 */
private suspend fun showUndoDeletion(
    snackbarHostState: SnackbarHostState,
    viewModel: ActivityViewModel,
    transaction: FinanceTransaction,
    application: PersonalFinanceApplication,
    accessibilityManager: AccessibilityManager?,
) = showUndo(snackbarHostState, application.getString(R.string.transaction_deleted), application, accessibilityManager) {
    viewModel.save(transaction)
}

/** The same 5 s Undo for any Activity change; [onUndo] runs only if Undo was tapped in time (#285 reuses it). */
internal suspend fun showUndo(
    snackbarHostState: SnackbarHostState,
    message: String,
    application: PersonalFinanceApplication,
    accessibilityManager: AccessibilityManager?,
    onUndo: suspend () -> Unit,
) {
    val visuals = UndoVisuals(
        message = message,
        actionLabel = application.getString(R.string.undo),
    )
    val result = coroutineScope {
        val timer = launch {
            snapshotFlow { snackbarHostState.currentSnackbarData }.first { it?.visuals === visuals }
            delay(
                accessibilityManager?.calculateRecommendedTimeoutMillis(
                    UNDO_WINDOW_MILLIS,
                    containsIcons = false,
                    containsText = true,
                    containsControls = true,
                ) ?: UNDO_WINDOW_MILLIS,
            )
            snackbarHostState.currentSnackbarData?.takeIf { it.visuals === visuals }?.dismiss()
        }
        snackbarHostState.showSnackbar(visuals).also { timer.cancel() }
    }
    if (result == SnackbarResult.ActionPerformed) onUndo()
}
