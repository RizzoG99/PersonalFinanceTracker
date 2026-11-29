package com.rizzog99.personalfinancetracker.features

import android.app.LocaleManager
import android.os.Build
import android.os.LocaleList
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rizzog99.personalfinancetracker.MainActivity
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import com.rizzog99.personalfinancetracker.features.home.CYCLE_FORECAST_TAG
import com.rizzog99.personalfinancetracker.features.home.THIS_CYCLE_CARD_TAG
import com.rizzog99.personalfinancetracker.ui.CaptureHarness
import com.rizzog99.personalfinancetracker.ui.theme.ThemeMode
import java.io.FileInputStream
import java.math.BigDecimal
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/** Runs on each AVD on demand with -e cycleCaptures true. Real configuration reaches the sheet window. */
@RunWith(AndroidJUnit4::class)
class ThisCycleCaptureTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private val app get() = instrumentation.targetContext.applicationContext as PersonalFinanceApplication
    private val rule = createAndroidComposeRule<MainActivity>()
    private val card = hasTestTag(THIS_CYCLE_CARD_TAG)
    private val detail = hasTestTag(CYCLE_FORECAST_TAG)

    @get:Rule
    val chain: RuleChain = RuleChain.outerRule(object : ExternalResource() {
        override fun before() {
            assumeTrue("capture matrix needs API 33+", Build.VERSION.SDK_INT >= 33)
            assumeTrue("run explicitly for PNG evidence", InstrumentationRegistry.getArguments().getString("cycleCaptures") == "true")
            runBlocking {
                app.pinLockRepository.clearPin()
                app.categoryRepository.seedDefaultsIfEmpty()
                app.preferencesRepository.setHideBalance(false)
                app.preferencesRepository.setBaseCurrency("EUR")
                app.preferencesRepository.setPulsePromptDismissed(true)
            }
        }
    }).around(rule)

    private enum class Fixture(val pace: Int, val income: String?, val spent: String, val history: Boolean) {
        ON_TRACK(R.string.cycle_pace_on_track, "1000", "100", true),
        FASTER(R.string.cycle_pace_faster, "1000", "200", true),
        BUILDING(R.string.cycle_pace_building, "1000", "200", false),
        NO_INCOME(R.string.cycle_pace_building, null, "200", false),
    }

    @Test
    fun ac05_captureCardAndForecastMatrix() {
        val localeManager = app.getSystemService(LocaleManager::class.java)
        val originalLocale = localeManager.applicationLocales
        val originalScale = shell("settings get system font_scale").trim()
        val originalTheme = runBlocking { app.preferencesRepository.themeMode.first() }
        val deviceWidth = rule.activity.resources.configuration.screenWidthDp
        val wide = deviceWidth >= 840
        val breakpointOnly = InstrumentationRegistry.getArguments().getString("cycleBreakpoint") == "true"
        val out = CaptureHarness.outputDir("this-cycle-299-$deviceWidth")
        val cells = listOf(Locale.US, Locale.ITALY).flatMap { locale ->
            listOf(ThemeMode.LIGHT, ThemeMode.DARK).flatMap { theme ->
                listOf(1f, 2f).map { scale ->
                    CaptureHarness.Cell("${locale.language}-${theme.name.lowercase()}-${(scale * 100).toInt()}", locale = locale, theme = theme, fontScale = scale)
                }
            }
        }
        try {
            val fixtures = if (breakpointOnly) listOf(Fixture.FASTER) else Fixture.entries
            fixtures.forEach { fixture ->
                seed(fixture)
                val selected = if (fixture.history && !breakpointOnly) cells else cells.filter { it.id in setOf("en-light-100", "it-dark-200") }
                selected.forEach { cell ->
                    val locale = requireNotNull(cell.locale)
                    localeManager.applicationLocales = LocaleList(locale)
                    shell("settings put system font_scale ${cell.fontScale}")
                    runBlocking { app.preferencesRepository.setThemeMode(cell.theme) }
                    rule.waitUntil(20_000) {
                        var applied = false
                        runCatching {
                            rule.activityRule.scenario.onActivity {
                                val configuration = it.resources.configuration
                                applied = configuration.fontScale == cell.fontScale &&
                                    configuration.locales[0].language == locale.language
                            }
                        }
                        applied && rule.activityRule.scenario.state == Lifecycle.State.RESUMED
                    }
                    val context = CaptureHarness.localeContext(app, locale)
                    val title = context.getString(R.string.this_cycle)
                    val ready = card and hasText(title) and hasText(context.getString(fixture.pace))
                    waitFor(ready)
                    val cardNode = rule.onNode(ready)
                    cardNode.performScrollTo().assertIsDisplayed().assert(isHeading())
                        .assert(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button))
                    assertEquals(context.getString(R.string.cycle_open_forecast), cardNode.fetchSemanticsNode().config.getOrNull(SemanticsActions.OnClick)?.label)

                    val name = "${fixture.name.lowercase()}-${cell.id}"
                    shot(out, "$name-card", isRoot())
                    cardNode.performClick()
                    val atPace = hasText(context.getString(R.string.cycle_at_this_pace)) and isHeading() and hasAnyAncestor(detail)
                    waitFor(atPace)
                    val root = if (wide) isRoot() else isRoot() and hasAnyDescendant(detail)
                    if (wide) {
                        val cardBounds = cardNode.assertIsDisplayed().fetchSemanticsNode().boundsInRoot
                        assertTrue(rule.onNode(detail).fetchSemanticsNode().boundsInRoot.left >= cardBounds.right)
                        if (breakpointOnly) {
                            val heading = hasText(title) and isHeading() and hasAnyAncestor(card)
                            rule.onNode(heading, useUnmergedTree = true).performScrollTo().assertIsDisplayed()
                        }
                    }
                    shot(out, "$name-forecast", root)
                    val categories = hasText(context.getString(R.string.cycle_where_going)) and isHeading() and hasAnyAncestor(detail)
                    rule.onNode(categories).assert(isHeading())
                    val categoryRow = hasText("Books") and hasAnyAncestor(detail)
                    rule.onNode(categoryRow).performScrollTo().assertIsDisplayed()
                    shot(out, "$name-categories", root)
                    val close = if (wide) hasContentDescription(context.getString(R.string.close)) else hasText(context.getString(R.string.done))
                    rule.onNode(close and hasClickAction()).performClick()
                    rule.waitUntil(20_000) { rule.onAllNodes(detail).fetchSemanticsNodes().isEmpty() }
                }
            }
        } finally {
            localeManager.applicationLocales = originalLocale
            if (originalScale == "null") shell("settings delete system font_scale")
            else shell("settings put system font_scale $originalScale")
            runBlocking { app.preferencesRepository.setThemeMode(originalTheme) }
        }
    }

    private fun seed(fixture: Fixture) = runBlocking {
        app.database.clearAllTables()
        app.categoryRepository.seedDefaultsIfEmpty()
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        val start = (10L..20L).map(today::minusDays).first { it.dayOfMonth <= 28 }
        app.preferencesRepository.setPayCycleStartDay(start.dayOfMonth)
        suspend fun add(id: String, amount: String, day: LocalDate, label: String) {
            app.transactionRepository.upsert(
                FinanceTransaction(id, day.atTime(12, 0).atZone(zone).toInstant(), BigDecimal(amount), "", label, null, "EUR", null, null),
            )
        }
        if (fixture.history) {
            val previous = start.minusMonths(1)
            add("history-start", "1", previous, "Salary")
            add("history-spend", "-100", previous.plusDays(1), "Books")
        }
        fixture.income?.let { add("income", it, start, "Salary") }
        add("spend", "-${fixture.spent}", start.plusDays(1), "Books")
    }

    private fun waitFor(matcher: SemanticsMatcher) =
        rule.waitUntil(20_000) { rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(dir: java.io.File, name: String, root: SemanticsMatcher) {
        rule.waitForIdle()
        instrumentation.uiAutomation.waitForIdle(300, 5_000)
        CaptureHarness.writeScreenPng(dir, name)
        CaptureHarness.writeSemantics(rule, dir, name, rule.onNode(root, useUnmergedTree = true))
    }

    private fun shell(command: String): String =
        instrumentation.uiAutomation.executeShellCommand(command).use { fd ->
            FileInputStream(fd.fileDescriptor).bufferedReader().use { it.readText() }
        }
}
