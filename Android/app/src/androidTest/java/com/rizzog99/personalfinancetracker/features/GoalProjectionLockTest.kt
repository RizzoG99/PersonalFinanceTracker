package com.rizzog99.personalfinancetracker.features

import android.view.accessibility.AccessibilityNodeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.ViewModelProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rizzog99.personalfinancetracker.MainActivity
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.data.security.PinLock
import com.rizzog99.personalfinancetracker.domain.goal.NewGoal
import com.rizzog99.personalfinancetracker.domain.security.PinCodec
import com.rizzog99.personalfinancetracker.features.security.AppLockSession
import com.rizzog99.personalfinancetracker.navigation.NavShellMarkers
import java.math.BigDecimal
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class GoalProjectionLockTest {
    private val app = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as PersonalFinanceApplication
    private val pin = "258036"
    private val salt = "1".repeat(32)
    private var goalId = ""
    private var now = 1_000_000L
    private val rule = createAndroidComposeRule<MainActivity>()

    @get:Rule
    val chain: RuleChain = RuleChain.outerRule(object : ExternalResource() {
        override fun before() = runBlocking {
            app.databaseProbed.first { it }
            app.pinLockRepository.state.first { it !is PinLock.Unknown }
            app.database.clearAllTables()
            app.categoryRepository.seedDefaultsIfEmpty()
            goalId = app.goalRepository.add(NewGoal("Locked goal", BigDecimal("500"))).id
            app.preferencesRepository.setBiometricEnabled(false)
            app.pinLockRepository.setPin(PinCodec.hash(pin, salt), salt)
        }
    }).around(rule)

    @After
    fun clearPin() = runBlocking { app.pinLockRepository.clearPin() }

    @Test
    fun ac06_relockProtectsTheOpenProjectionUntilUnlock() {
        val pinTitle = hasText(app.getString(R.string.pin_unlock_title))
        val prompt = app.getString(R.string.goal_contribute_detail)
        val detailPrompt = hasText(prompt) and hasAnyAncestor(hasTestTag("goal-detail"))
        rule.waitUntil(20_000) { rule.onAllNodes(pinTitle).fetchSemanticsNodes().isNotEmpty() }
        rule.activityRule.scenario.onActivity { ViewModelProvider(it)[AppLockSession::class.java].clock = { now } }
        unlock(pinTitle)

        val tabs = NavShellMarkers()
        val wideGoal = tabs.tab(tabs.goalsItem)
        val compactPlan = tabs.tab(tabs.planTab)
        rule.waitUntil(20_000) { rule.onAllNodes(wideGoal or compactPlan).fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(wideGoal or compactPlan).performClick()
        val card = "goal-card-$goalId"
        rule.waitUntil(20_000) { rule.onAllNodes(hasTestTag(card)).fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag(card).performScrollTo().performClick()
        rule.onNode(detailPrompt).assertExists()

        rule.activityRule.scenario.moveToState(Lifecycle.State.CREATED)
        now += 31_000
        rule.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
        rule.waitUntil(20_000) { rule.onAllNodes(pinTitle).fetchSemanticsNodes().isNotEmpty() }
        // The sheet remains mounted behind the lock. TalkBack follows the active lock window.
        val automation = InstrumentationRegistry.getInstrumentation().uiAutomation
        val title = app.getString(R.string.pin_unlock_title)
        rule.waitUntil(20_000) {
            title in windowTexts(automation.rootInActiveWindow)
        }
        val activeTexts = windowTexts(automation.rootInActiveWindow)
        assertTrue(activeTexts.none { prompt in it || "Locked goal" in it })
        unlock(pinTitle)
        rule.onNode(detailPrompt).assertExists()
    }

    private fun unlock(pinTitle: SemanticsMatcher) {
        for (digit in pin) {
            val key = hasText(digit.toString()) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)
            rule.onNode(key).performClick()
        }
        rule.waitUntil(20_000) { rule.onAllNodes(pinTitle).fetchSemanticsNodes().isEmpty() }
    }

    private fun windowTexts(root: AccessibilityNodeInfo?): List<String> = buildList {
        // Compose exposes virtual children; platform findAccessibilityNodeInfosByText
        // need not search those nodes. Read the active tree as ForegroundRelockTest does.
        fun walk(node: AccessibilityNodeInfo?) {
            if (node == null) return
            node.text?.let { add(it.toString()) }
            node.contentDescription?.let { add(it.toString()) }
            repeat(node.childCount) { walk(node.getChild(it)) }
        }
        walk(root)
    }
}
