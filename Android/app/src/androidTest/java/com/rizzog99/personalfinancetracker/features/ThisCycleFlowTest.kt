package com.rizzog99.personalfinancetracker.features

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.rizzog99.personalfinancetracker.PersonalFinanceApplication
import com.rizzog99.personalfinancetracker.R
import com.rizzog99.personalfinancetracker.domain.transaction.FinanceTransaction
import com.rizzog99.personalfinancetracker.features.home.CYCLE_FORECAST_TAG
import com.rizzog99.personalfinancetracker.features.home.THIS_CYCLE_CARD_TAG
import com.rizzog99.personalfinancetracker.navigation.NavShellMarkers
import com.rizzog99.personalfinancetracker.navigation.PersonalFinanceNavHost
import com.rizzog99.personalfinancetracker.ui.formatters.formatCurrency
import com.rizzog99.personalfinancetracker.ui.theme.PersonalFinanceTheme
import com.rizzog99.personalfinancetracker.ui.theme.ThemeMode
import java.math.BigDecimal
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * #299 on the real store through the production Home (NavHost harness, compact unless stated).
 * Dates are relative to the device's today (D-04); exact cycle rules live in the JVM
 * `CycleSummaryCalculatorTest`.
 */
@RunWith(AndroidJUnit4::class)
class ThisCycleFlowTest {

    @get:Rule
    val rule = createComposeRule()

    private val app = InstrumentationRegistry.getInstrumentation().targetContext.applicationContext as PersonalFinanceApplication
    private fun string(id: Int, vararg args: Any) = app.getString(id, *args)
    private val zone = ZoneId.systemDefault()
    private var ids = 0

    @Before
    fun setUp() = runBlocking {
        app.database.clearAllTables()
        app.categoryRepository.seedDefaultsIfEmpty()
        app.preferencesRepository.setPayCycleStartDay(1)
        app.preferencesRepository.setSafeToSpendBufferPercent(5)
        app.preferencesRepository.setHideBalance(false)
        app.preferencesRepository.setBaseCurrency("EUR")
    }

    private fun waitFor(condition: () -> Boolean) = rule.waitUntil(20_000, condition)
    private fun exists(matcher: SemanticsMatcher) = rule.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty()
    private fun euro(amount: String) = formatCurrency(BigDecimal(amount), "EUR")
    private val card get() = hasTestTag(THIS_CYCLE_CARD_TAG)
    private fun inForecast(matcher: SemanticsMatcher) = matcher and hasAnyAncestor(hasTestTag(CYCLE_FORECAST_TAG))

    private fun add(amount: String, at: Instant, label: String = "Books") = runBlocking {
        app.transactionRepository.upsert(
            FinanceTransaction(
                id = "cycle-${ids++}", timestamp = at, amount = BigDecimal(amount), note = "", categoryLabel = label,
                categoryId = null, currencyCode = "EUR", goalId = null, recurrenceRuleId = null,
            ),
        )
    }

    private fun LocalDate.at(hour: Int, minute: Int = 0): Instant = atTime(hour, minute).atZone(zone).toInstant()

    /**
     * A pay cycle that started 10–20 days ago (so a verdict is allowed), with one eligible earlier
     * cycle: a marker row at its start, €100 spent on its day 2. This cycle: €1000 in, [spent] on day 2.
     * On track at 100, Faster at 200 (> 100 × 1.1).
     */
    private fun paceFixture(spent: String) {
        val today = LocalDate.now(zone)
        val start = (10..20).map { today.minusDays(it.toLong()) }.first { it.dayOfMonth <= 28 }
        runBlocking { app.preferencesRepository.setPayCycleStartDay(start.dayOfMonth) }
        val previous = start.minusMonths(1)
        add("1", previous.at(0, 30), label = "Marker")
        add("-100", previous.plusDays(1).at(12))
        add("1000", start.at(0, 30), label = "Salary")
        add("-$spent", start.plusDays(1).at(12))
    }

    private fun host(widthDp: Int = 411) {
        rule.setContent {
            val configuration = Configuration(LocalContext.current.resources.configuration).apply { screenWidthDp = widthDp }
            CompositionLocalProvider(LocalConfiguration provides configuration) {
                PersonalFinanceTheme(themeMode = ThemeMode.LIGHT) {
                    Box(Modifier.width(widthDp.dp).fillMaxHeight().testTag(HOST)) { PersonalFinanceNavHost() }
                }
            }
        }
        waitFor { exists(hasText(string(R.string.safe_to_spend)) and isHeading()) }
    }

    @Test
    fun ac05_cardReplacesTheInterimTilesAndBuildsWithoutHistory() {
        add("1000", Instant.now())
        add("-200", Instant.now())
        host()
        waitFor { exists(card) }
        assertTrue(exists(card and hasText(string(R.string.this_cycle))))
        assertTrue(exists(card and hasText(euro("1000"))))
        assertTrue(exists(card and hasText(euro("200"))))
        assertTrue("Saved = 1000 − 200", exists(card and hasText(euro("800"))))
        assertTrue(exists(card and hasText(string(R.string.cycle_pace_building))))
        assertFalse("the #298 interim tiles are gone", exists(hasText(string(R.string.filter_income))))
        val forecastSentences = listOf(
            string(R.string.cycle_forecast_in_line),
            string(R.string.cycle_forecast_above, euro("200")),
            string(R.string.cycle_forecast_below, euro("200")),
        )
        forecastSentences.forEach { sentence ->
            assertFalse("no forecast sentence while building: $sentence", exists(card and hasText(sentence, substring = true)))
        }
    }

    @Test
    fun ac01_noIncomeShowsOnlyOut() {
        add("-200", Instant.now())
        host()
        waitFor { exists(card) }
        assertTrue(exists(card and hasText(string(R.string.cycle_out))))
        assertFalse(exists(card and hasText(string(R.string.cycle_in))))
        assertFalse(exists(card and hasText(string(R.string.cycle_saved))))
    }

    @Test
    fun ac01_emptyCycleHasNoCard() {
        add("-50", Instant.now().minusSeconds(60L * 60 * 24 * 45))
        host()
        rule.waitForIdle()
        assertFalse(exists(card))
    }

    @Test
    fun ac02_onTrackSaysSoInLineWithUsual() {
        paceFixture(spent = "100")
        host()
        waitFor { exists(card and hasText(string(R.string.cycle_pace_on_track))) }
        assertTrue(exists(card and hasText(string(R.string.cycle_forecast_in_line))))
    }

    @Test
    fun ac03_fasterNamesTheDriverAndOpensTheDetail() {
        paceFixture(spent = "200")
        host()
        waitFor { exists(card and hasText(string(R.string.cycle_pace_faster))) }
        val sentence = string(R.string.cycle_forecast_above, euro("100")) + " " + string(R.string.cycle_mostly_one, "Books (+${euro("100")})")
        assertTrue(exists(card and hasText(sentence)))

        rule.onNode(card).performScrollTo().performClick()
        waitFor { exists(inForecast(hasText(string(R.string.cycle_at_this_pace)))) }
        // projected = 200 + usual 100 − usual-so-far 100; one point above the usual 100.
        assertTrue(exists(inForecast(hasText(euro("200")) and hasText(string(R.string.cycle_expected_by_payday)))))
        assertTrue(exists(inForecast(hasText(string(R.string.cycle_usually, euro("100"), euro("100"))))))
        assertTrue(exists(inForecast(hasText(string(R.string.cycle_where_going)) and isHeading())))
        assertTrue(exists(inForecast(hasText("Books") and hasText(string(R.string.cycle_plus_vs_usual, euro("100"))))))

        rule.onNode(hasText(string(R.string.done)) and hasClickAction()).performClick()
        waitFor { !exists(hasTestTag(CYCLE_FORECAST_TAG)) }
    }

    @Test
    fun ac05_hiddenAmountsMaskTheCardAndTheDetail() {
        paceFixture(spent = "200")
        host()
        waitFor { exists(card and hasText(string(R.string.cycle_pace_faster))) }
        rule.onNode(hasContentDescription(string(R.string.hide_balance)) and hasClickAction()).performClick()
        waitFor { exists(card and hasText("••••")) }
        listOf("1000", "800", "200", "100").forEach { amount ->
            assertFalse("the card still shows $amount", exists(card and hasText(euro(amount), substring = true)))
        }
        rule.onNode(card).performScrollTo().performClick()
        waitFor { exists(inForecast(hasText(string(R.string.cycle_at_this_pace)))) }
        assertTrue(exists(inForecast(hasText("••••"))))
        assertFalse(exists(inForecast(hasText(euro("200")))))
        assertFalse(exists(inForecast(hasText(euro("100"), substring = true))))
    }

    /** Only meaningful on a really wide window (Pixel_Tablet / CI tablet job): skipped on phones. */
    @Test
    fun ac03_wideOpensTheDetailBesideHome() {
        val deviceWidth = app.resources.configuration.screenWidthDp
        assumeTrue("needs a wide device, this one is ${deviceWidth}dp", deviceWidth >= 900)
        paceFixture(spent = "200")
        host(deviceWidth)
        val hostWidth = with(rule.density) { rule.onNodeWithTag(HOST).fetchSemanticsNode().size.width.toDp().value }
        assertTrue("host is ${hostWidth}dp, device ${deviceWidth}dp", abs(hostWidth - deviceWidth) <= 1f)
        waitFor { exists(card) }
        rule.onNode(card).performScrollTo().performClick()
        waitFor { exists(hasTestTag(CYCLE_FORECAST_TAG)) }
        val cardBounds = rule.onNode(card).assertIsDisplayed().fetchSemanticsNode().boundsInRoot
        val panelBounds = rule.onNode(hasTestTag(CYCLE_FORECAST_TAG)).fetchSemanticsNode().boundsInRoot
        assertTrue("panel ($panelBounds) beside the card ($cardBounds)", panelBounds.left >= cardBounds.right)
        rule.onNode(hasContentDescription(string(R.string.close)) and hasClickAction()).assertIsDisplayed()
        Espresso.pressBack()
        waitFor { !exists(hasTestTag(CYCLE_FORECAST_TAG)) }
        assertTrue(exists(card))
    }

    @Test
    fun ac04_insightsNoLongerShowsTheOldPaceCard() {
        paceFixture(spent = "200")
        host()
        with(NavShellMarkers()) { rule.selectTab(insightsTab) }
        waitFor { exists(hasText(string(R.string.explorer_breakdown))) }
        // The removed card's copy, by literal: its string resources are gone.
        listOf("Watch your pace", "Under last month’s pace", "On track this month", "Keep logging to unlock insights").forEach {
            assertFalse("'$it' still on Insights", exists(hasText(it)))
        }
        assertEquals(false, exists(card))
    }

    private companion object {
        const val HOST = "thisCycleFlowHost"
    }
}
