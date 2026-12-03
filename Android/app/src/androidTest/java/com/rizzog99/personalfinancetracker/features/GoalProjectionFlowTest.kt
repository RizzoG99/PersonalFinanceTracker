package com.rizzog99.personalfinancetracker.features

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.goal.FinanceGoal
import com.rizzog99.personalfinancetracker.domain.goal.NewGoal
import com.rizzog99.personalfinancetracker.domain.recurrence.NewRecurrenceRule
import com.rizzog99.personalfinancetracker.domain.recurrence.RecurrenceFrequency
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import com.rizzog99.personalfinancetracker.features.plan.GoalsScreen
import com.rizzog99.personalfinancetracker.features.plan.PlanScreen
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatWholeCurrency
import com.rizzog99.personalfinancetracker.ui.theme.PersonalFinanceTheme
import java.math.BigDecimal
import java.time.Clock
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class GoalProjectionFlowTest {
    @get:Rule val rule = createComposeRule()

    private val app = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as PersonalFinanceApplication
    private val locale get() = app.resources.configuration.locales[0]
    private val zone = ZoneId.of("Europe/Rome")
    private val clock = Clock.fixed(day("2026-10-10"), zone)

    @Before
    fun resetDatabase() = runBlocking {
        app.databaseProbed.first { it }
        app.database.clearAllTables()
        app.categoryRepository.seedDefaultsIfEmpty()
    }

    @Test
    fun ac01_plannedSourceUpdatesToRecentInTheOpenDetail() {
        val goal = addGoal("Japan", "3000")
        val planned = runBlocking {
            contribute(goal, "1350", "2026-07-09")
            contribute(goal, "150", "2026-07-10")
            contribute(goal, "150", "2026-08-05")
            contribute(goal, "150", "2026-09-05")
            addRule(goal, "200")
        }
        openScreen()
        openGoal(goal)
        assertText(R.string.goal_estimate_detail, "March 2027")
        assertText(R.string.goal_source_planned_amount, whole("200"))

        runBlocking { app.recurrenceRepository.stop(planned.id, day("2026-10-09")) }
        assertText(R.string.goal_estimate_detail, "May 2027")
        assertText(R.string.goal_source_recent_amount, whole("150"))
    }

    @Test
    fun ac02_deadlineStatesShowTheAmountAndAnExplanation() {
        val behind = addGoal("Emergency fund", "3000", "2027-04-10")
        val onTrack = addGoal("Holiday", "600", "2026-12-01")
        val noPace = addGoal("Course", "900", "2026-12-31")
        runBlocking {
            contribute(behind, "1000", "2026-09-05")
            addRule(behind, "220")
            addRule(onTrack, "200")
        }
        openScreen()
        openGoal(behind)
        assertText(R.string.goal_behind_detail, "April 2027", whole("286"), whole("220"))
        assertText(R.string.goal_source_planned)
        dismissDetail()
        openGoal(onTrack)
        assertText(R.string.goal_on_track, "December")
        dismissDetail()
        openGoal(noPace)
        assertText(R.string.goal_save_monthly_detail, whole("300"), "December")
    }

    @Test
    fun ac03_overdueNoPaceAndReachedHaveDistinctDetails() {
        val overdue = addGoal("Motorbike", "2000", "2026-09-10")
        val overdueWithoutPace = addGoal("New desk", "900", "2026-09-10")
        val finished = addGoal("Rome", "400")
        val blank = addGoal("Bike", "800")
        runBlocking {
            listOf("2026-07-10", "2026-08-05", "2026-09-05").forEach { contribute(overdue, "100", it) }
            contribute(finished, "450", "2026-10-05")
        }
        openScreen()
        openGoal(overdue)
        assertText(R.string.goal_overdue_estimate_detail, "February 2028")
        dismissDetail()
        openGoal(overdueWithoutPace)
        assertText(R.string.goal_overdue_detail)
        dismissDetail()
        openGoal(blank)
        assertText(R.string.goal_contribute_detail)
        dismissDetail()
        openGoal(finished)
        assertText(R.string.goal_reached_title)
        rule.onNode(hasText(app.getString(R.string.add_funds)) and hasClickAction()).assertDoesNotExist()
    }

    @Test
    fun ac05_cancelAndConfirmKeepTheCardAndOpenDetailInSync() {
        val goal = addGoal("Camera", "500")
        openScreen()
        openGoal(goal)
        assertSaved("0")
        enterContribution()
        tap(R.string.cancel)
        assertSaved("0")
        assertEquals(0, stored(goal).size)

        enterContribution()
        tap(R.string.goal_confirm_contribution)
        assertSaved("100")
        assertText(R.string.goal_estimate_detail, "January 2027")
        assertText(R.string.goal_source_recent_amount, whole("100"))
        val transfer = stored(goal).single()
        assertEquals(0, BigDecimal("-100").compareTo(transfer.amount))
        assertEquals(clock.instant(), transfer.timestamp)
        dismissDetail()
        rule.onNode(
            hasTestTag("goal-card-${goal.id}") and
                hasText(app.getString(R.string.goal_estimate_detail, "January 2027")),
        ).performScrollTo().assertIsDisplayed()
    }

    @Test
    fun ac06_emptyStoreOffersTheFirstGoal() {
        openScreen()
        val label = if (isWide) R.string.new_goal else R.string.add_goal
        val action = hasText(app.getString(label)) and hasClickAction()
        rule.waitUntil(20_000) { rule.onAllNodes(action).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(action).performScrollTo().assertIsDisplayed()
    }

    private val isWide get() = app.resources.configuration.screenWidthDp >= 840

    private fun openScreen() {
        rule.setContent {
            PersonalFinanceTheme {
                if (isWide) {
                    GoalsScreen(false, {}, {}, goalClock = clock)
                } else {
                    PlanScreen(false, {}, {}, {}, {}, {}, {}, goalClock = clock)
                }
            }
        }
    }

    private fun addGoal(name: String, target: String, deadline: String? = null) = runBlocking {
        app.goalRepository.add(NewGoal(name, BigDecimal(target), deadline?.let(::day)))
    }

    private suspend fun contribute(goal: FinanceGoal, amount: String, date: String) {
        app.transactionRepository.upsert(
            FinanceTransaction(
                id = "${goal.id}-$date", timestamp = day(date), amount = BigDecimal(amount).negate(),
                note = "", categoryLabel = "→ ${goal.name}", categoryId = null, currencyCode = "EUR", goalId = goal.id,
                recurrenceRuleId = null,
            ),
        )
    }

    private suspend fun addRule(goal: FinanceGoal, amount: String) = app.recurrenceRepository.create(
        NewRecurrenceRule(
            frequency = RecurrenceFrequency.MONTHLY, interval = 1, startDate = day("2027-01-01"),
            amount = BigDecimal(amount).negate(), note = "", categoryLabel = "→ ${goal.name}",
            categoryId = null, currencyCode = "EUR", goalId = goal.id,
        ),
    )

    private fun stored(goal: FinanceGoal) = runBlocking {
        app.transactionRepository.observeAll().first().filter { it.goalId == goal.id }
    }

    private fun day(value: String) = LocalDate.parse(value).atTime(12, 0).atZone(zone).toInstant()

    private fun whole(value: String) = formatWholeCurrency(BigDecimal(value), "EUR", locale)

    private fun openGoal(goal: FinanceGoal) {
        val tag = "goal-card-${goal.id}"
        rule.waitUntil(20_000) { rule.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag(tag).performScrollTo().performClick()
        rule.onNodeWithTag("goal-detail").assertIsDisplayed()
    }

    private fun dismissDetail() {
        // On API 26, Back can dismiss the keyboard while the goal sheet stays open.
        // The modal handle exposes its own dismiss action to accessibility services.
        rule.onNode(SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss))
            .performSemanticsAction(SemanticsActions.Dismiss)
        rule.waitUntil(20_000) { rule.onAllNodes(hasTestTag("goal-detail")).fetchSemanticsNodes().isEmpty() }
    }

    private fun enterContribution() {
        tap(R.string.add_funds)
        rule.onNode(hasSetTextAction()).performTextReplacement("100")
    }

    private fun tap(id: Int) = rule.onNode(hasText(app.getString(id)) and hasClickAction()).performScrollTo().performClick()

    private fun assertText(id: Int, vararg args: String) {
        val value = hasText(app.getString(id, *args)) and hasAnyAncestor(hasTestTag("goal-detail"))
        rule.waitUntil(20_000) { rule.onAllNodes(value).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(value).performScrollTo().assertIsDisplayed()
    }

    private fun assertSaved(value: String) {
        val row = hasText(app.getString(R.string.goal_saved)) and hasText(formatCurrency(BigDecimal(value), "EUR", locale))
        rule.waitUntil(20_000) { rule.onAllNodes(row).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(row).performScrollTo().assertIsDisplayed()
    }
}
