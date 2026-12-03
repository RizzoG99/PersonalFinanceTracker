package com.rizzog99.personalfinancetracker.ui

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.goal.FinanceGoal
import com.rizzog99.personalfinancetracker.domain.goal.GoalPaceSource
import com.rizzog99.personalfinancetracker.domain.goal.GoalProjection
import com.rizzog99.personalfinancetracker.domain.goal.GoalProjectionState
import com.rizzog99.personalfinancetracker.features.insights.GoalDetailContent
import com.rizzog99.personalfinancetracker.features.insights.GoalGrid
import com.rizzog99.personalfinancetracker.features.insights.GoalProgress
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.formatters.formatWholeCurrency
import com.rizzog99.personalfinancetracker.ui.theme.PersonalFinanceTheme
import com.rizzog99.personalfinancetracker.ui.theme.ThemeMode
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** AC-04: production grid and detail body at both text scales, appearances and locales. */
@RunWith(AndroidJUnit4::class)
class GoalProjectionCaptureTest {
    @get:Rule val rule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val width = context.resources.configuration.screenWidthDp
    private val isWide = width >= 840
    private val today = LocalDate.parse("2026-10-10")
    private val zone = ZoneId.of("Europe/Rome")
    private val december = LocalDate.parse("2026-12-01")
    private val april = LocalDate.parse("2027-04-10")
    private val september = LocalDate.parse("2026-09-10")
    private val reached = GoalProjectionState.Reached
    private val fixtures = listOf(
        fixture("japan", "Japan trip", "1800.40", "3000.80", "200", GoalProjectionState.Estimated(YearMonth.parse("2027-04"))),
        fixture("emergency", "Emergency fund", "1000", "3000", "220", GoalProjectionState.Behind(BigDecimal("286"), april), april),
        fixture("holiday", "Holiday", "0", "600", "200", GoalProjectionState.OnTrack(YearMonth.from(december), december), december),
        fixture("course", "English course", "0", "900", "0", GoalProjectionState.NeedsContribution(BigDecimal("300"), december), december),
        fixture("bike", "New bike", "0", "800", "0", GoalProjectionState.NeedsContribution(null, null)),
        fixture("motorbike", "Motorbike", "300", "2000", "100", GoalProjectionState.Overdue(YearMonth.parse("2028-02")), september, planned = false),
        fixture("desk", "New desk", "200", "1000", "0", GoalProjectionState.Overdue(null), september, planned = false),
        fixture("rome", "Rome weekend", "450", "400", "0", reached),
    )

    @Test
    fun ac04_captureGridAndEachDetailAcrossLocalVariants() {
        val device = if (isWide) "wide" else "compact"
        val output = CaptureHarness.outputDir("goal-projections-$device")
        val cells = listOf(Locale.US, Locale.ITALY).flatMap { locale ->
            listOf(ThemeMode.LIGHT, ThemeMode.DARK).flatMap { theme ->
                listOf(1f, 2f).map { font ->
                    CaptureHarness.Cell("${locale.language}-${theme.name.lowercase()}-$font", locale, width, theme, font)
                }
            }
        }
        val cell = mutableStateOf(cells.first())
        val selected = mutableStateOf<GoalProgress?>(null)
        rule.setContent {
            val current = cell.value
            val localized = CaptureHarness.localeContext(LocalContext.current, current.locale)
            val config = Configuration(localized.resources.configuration).apply { fontScale = current.fontScale }
            CompositionLocalProvider(
                LocalContext provides localized,
                LocalConfiguration provides config,
                LocalDensity provides Density(LocalDensity.current.density, current.fontScale),
            ) {
                PersonalFinanceTheme(current.theme) {
                    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
                        Box(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.TopCenter) {
                            val detail = selected.value
                            if (detail == null) {
                                Box(Modifier.width(if (isWide) 900.dp else (width - 32).dp).verticalScroll(rememberScrollState())) {
                                    GoalGrid(fixtures, "EUR", today, zone) {}
                                }
                            } else {
                                key(detail.goal.id) {
                                    GoalDetailContent(
                                        detail, "EUR", today, zone, {}, {}, { _, _ -> },
                                        Modifier.width(if (isWide) 560.dp else (width - 32).dp).verticalScroll(rememberScrollState()),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        for (variant in cells) {
            rule.runOnIdle {
                cell.value = variant
                selected.value = null
            }
            val locale = requireNotNull(variant.locale)
            val localized = CaptureHarness.localeContext(context, locale)
            val card = rule.onNodeWithTag("goal-card-japan")
            val expectedMoney = localized.getString(
                R.string.goal_card_amounts,
                formatWholeCurrency(BigDecimal("1800.40"), "EUR", locale),
                formatWholeCurrency(BigDecimal("3000.80"), "EUR", locale),
            )
            card.assert(hasText(expectedMoney))
            val month = if (locale == Locale.ITALY) "aprile 2027" else "April 2027"
            card.assert(hasText(localized.getString(R.string.goal_estimate_detail, month)))
            val first = card.fetchSemanticsNode().boundsInRoot
            val second = rule.onNodeWithTag("goal-card-emergency").fetchSemanticsNode().boundsInRoot
            val third = rule.onNodeWithTag("goal-card-holiday").fetchSemanticsNode().boundsInRoot
            if (variant.fontScale == 2f) {
                assertEquals(first.left, second.left, 1f)
                assertTrue(third.top > second.top && second.top > first.top)
            } else {
                assertEquals(first.top, second.top, 1f)
                assertEquals(first.height, second.height, 1f)
                if (isWide) assertEquals(first.top, third.top, 1f)
                else assertTrue(third.top > first.top)
            }
            CaptureHarness.writePng(rule, output, "${variant.id}-grid")
            CaptureHarness.writeSemantics(rule, output, "${variant.id}-grid")

            for (detail in fixtures) {
                rule.runOnIdle { selected.value = detail }
                val exactAmount = formatCurrency(detail.currentAmount, "EUR", locale)
                rule.onNode(hasText(localized.getString(R.string.goal_saved)) and hasText(exactAmount)).assertExists()
                val name = "${variant.id}-${detail.goal.id}"
                CaptureHarness.writePng(rule, output, name)
                CaptureHarness.writeSemantics(rule, output, name)
                if (variant.fontScale == 2f) {
                    val action = if (detail.projection.state == reached) R.string.goal_reached_title else R.string.add_funds
                    rule.onNode(hasText(localized.getString(action))).performScrollTo()
                    CaptureHarness.writePng(rule, output, "$name-bottom")
                    CaptureHarness.writeSemantics(rule, output, "$name-bottom")
                }
            }
        }
    }

    private fun fixture(
        id: String,
        name: String,
        saved: String,
        target: String,
        pace: String,
        state: GoalProjectionState,
        deadline: LocalDate? = null,
        planned: Boolean = true,
    ): GoalProgress {
        val goal = FinanceGoal(
            id, name, BigDecimal(target), deadline?.atStartOfDay(zone)?.toInstant(), "categoryIndigo", "star.fill", Instant.EPOCH,
        )
        val source = if (planned) GoalPaceSource.PLANNED else GoalPaceSource.RECENT
        return GoalProgress(goal, GoalProjection(BigDecimal(saved), BigDecimal(pace), source, state))
    }
}
