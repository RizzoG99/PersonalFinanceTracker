package com.rizzog99.personalfinancetracker.features.insights

import com.rizzog99.personalfinancetracker.data.preferences.UserPreferencesRepository
import com.rizzog99.personalfinancetracker.domain.goal.FinanceGoal
import com.rizzog99.personalfinancetracker.features.states.FakeCategoryRepository
import com.rizzog99.personalfinancetracker.features.states.FakeGoalRepository
import com.rizzog99.personalfinancetracker.features.states.FakePreferencesDataStore
import com.rizzog99.personalfinancetracker.features.states.FakeTransactionRepository
import com.rizzog99.personalfinancetracker.features.states.transaction
import java.math.BigDecimal
import java.time.Clock
import java.time.Instant
import java.time.ZoneOffset
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * #300 AC-02: a transfer counts toward its goal's saved amount and stays out of the category
 * breakdown (iOS `InsightsViewModel.swift:158`, `:350-354` at b649dff).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class InsightsGoalTransferTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val clock = Clock.fixed(Instant.parse("2026-09-20T12:00:00Z"), ZoneOffset.UTC)

    @Before fun setUp() = Dispatchers.setMain(dispatcher)
    @After fun tearDown() = Dispatchers.resetMain()

    @Test
    fun ac02_transfersCountAsSavedNotSpent() = runTest(dispatcher) {
        val emergencyFund = FinanceGoal("goal-ef", "Emergency fund", BigDecimal("5000"), null, "categoryIndigo", "star.fill", Instant.EPOCH)
        val vm = InsightsViewModel(
            transactionRepository = FakeTransactionRepository(
                listOf(
                    transaction("t", "-80.00", categoryLabel = "→ Emergency fund").copy(goalId = "goal-ef"),
                    transaction("f", "-30.00", categoryLabel = "Food"),
                ),
            ),
            goalRepository = FakeGoalRepository(listOf(emergencyFund)),
            preferencesRepository = UserPreferencesRepository(FakePreferencesDataStore()),
            categoryRepository = FakeCategoryRepository(emptyList()),
            clock = clock,
            zoneId = ZoneOffset.UTC,
        )
        backgroundScope.launch(dispatcher) { vm.uiState.collect {} }
        advanceUntilIdle()

        val state = vm.uiState.value
        assertEquals(0, BigDecimal("80.00").compareTo(state.goals.single().currentAmount))
        assertEquals(listOf("Food"), state.explorer.trends.map { it.label })
    }

    @Test
    fun ac01_savedContributionsAreConvertedToTheBaseCurrency() = runTest(dispatcher) {
        val goal = FinanceGoal("goal", "Japan", BigDecimal("3000"), null, "categoryIndigo", "star.fill", Instant.EPOCH)
        val transfer = transaction("usd", "-108.00", categoryLabel = "→ Japan")
            .copy(goalId = goal.id, currencyCode = "USD")
        val vm = InsightsViewModel(
            transactionRepository = FakeTransactionRepository(listOf(transfer)),
            goalRepository = FakeGoalRepository(listOf(goal)),
            preferencesRepository = UserPreferencesRepository(FakePreferencesDataStore()),
            categoryRepository = FakeCategoryRepository(emptyList()),
            clock = clock,
            zoneId = ZoneOffset.UTC,
        )
        backgroundScope.launch(dispatcher) { vm.uiState.collect {} }
        advanceUntilIdle()

        assertEquals(0, BigDecimal("100").compareTo(vm.uiState.value.goals.single().currentAmount))
    }

    @Test
    fun ac06_goalRuleReadWaitsThenReportsAndRecoversFromFailure() = runTest(dispatcher) {
        val goal = FinanceGoal("goal", "Japan", BigDecimal("3000"), null, "categoryIndigo", "star.fill", Instant.EPOCH)
        val releaseFailure = CompletableDeferred<Unit>()
        var attempts = 0
        val vm = InsightsViewModel(
            transactionRepository = FakeTransactionRepository(emptyList()),
            goalRepository = FakeGoalRepository(listOf(goal)),
            preferencesRepository = UserPreferencesRepository(FakePreferencesDataStore()),
            categoryRepository = FakeCategoryRepository(emptyList()),
            clock = clock,
            zoneId = ZoneOffset.UTC,
            goalRules = flow {
                if (++attempts == 1) {
                    releaseFailure.await()
                    error("Injected rule read failure")
                }
                emit(emptyList())
            },
        )
        backgroundScope.launch(dispatcher) { vm.uiState.collect {} }
        advanceUntilIdle()
        assertTrue(vm.uiState.value.isLoading)
        assertTrue(vm.uiState.value.goals.isEmpty())

        releaseFailure.complete(Unit)
        advanceUntilIdle()
        assertTrue(vm.uiState.value.isError)
        assertFalse(vm.uiState.value.isLoading)

        vm.retry()
        advanceUntilIdle()
        assertFalse(vm.uiState.value.isError)
        assertFalse(vm.uiState.value.isLoading)
        assertEquals(goal.id, vm.uiState.value.goals.single().goal.id)
    }
}
