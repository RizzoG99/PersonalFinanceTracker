package com.rizzog99.personalfinancetracker.ui.formatters

import java.math.BigDecimal
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Test

class FinanceFormattersTest {
    @Test
    fun `keeps the sign attached to positive and negative currency values`() {
        val originalLocale = Locale.getDefault()
        Locale.setDefault(Locale.US)

        try {
            assertEquals("+\u2060€2,500.00", formatSignedCurrency(BigDecimal("2500"), "EUR"))
            assertEquals("−\u2060€2,500.00", formatSignedCurrency(BigDecimal("-2500"), "EUR"))
        } finally {
            Locale.setDefault(originalLocale)
        }
    }

    @Test
    fun formatsCompactCycleAmountsAtThousandsAndMillionsThresholds() {
        val originalLocale = Locale.getDefault()
        try {
            Locale.setDefault(Locale.US)
            assertEquals("€999.50", formatCompactCurrency(BigDecimal("999.50"), "EUR"))
            assertEquals("1K €", formatCompactCurrency(BigDecimal("1000"), "EUR"))
            assertEquals("1.2K €", formatCompactCurrency(BigDecimal("1234"), "EUR"))
            assertEquals("1M €", formatCompactCurrency(BigDecimal("1000000"), "EUR"))
            assertEquals("2.5M €", formatCompactCurrency(BigDecimal("2500000"), "EUR"))
            Locale.setDefault(Locale.ITALY)
            assertEquals("1,2K €", formatCompactCurrency(BigDecimal("1234"), "EUR"))
        } finally {
            Locale.setDefault(originalLocale)
        }
    }
}
