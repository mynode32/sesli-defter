import 'package:flutter/material.dart';
import 'package:sesli_defter/models/ledger_entry.dart';

class AppTheme {
  static const Color background = Color(0xFFFAF8F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFEAE4DC);
  static const Color textPrimary = Color(0xFF1C1917);
  static const Color textSecondary = Color(0xFF57534E);
  static const Color primaryGreen = Color(0xFF1B5E20);
  static const Color listeningAmber = Color(0xFFD97706);

  static const Color incomeColor = Color(0xFF15803D);
  static const Color incomeBg = Color(0xFFDCFCE7);
  static const Color expenseColor = Color(0xFFB91C1C);
  static const Color expenseBg = Color(0xFFFEE2E2);
  static const Color receivableColor = Color(0xFFC2410C);
  static const Color receivableBg = Color(0xFFFFEDD5);
  static const Color payableColor = Color(0xFF6D28D9);
  static const Color payableBg = Color(0xFFEDE9FE);

  static Color colorForType(EntryType type) {
    switch (type) {
      case EntryType.income:
        return incomeColor;
      case EntryType.expense:
        return expenseColor;
      case EntryType.receivable:
        return receivableColor;
      case EntryType.payable:
        return payableColor;
    }
  }

  static Color bgForType(EntryType type) {
    switch (type) {
      case EntryType.income:
        return incomeBg;
      case EntryType.expense:
        return expenseBg;
      case EntryType.receivable:
        return receivableBg;
      case EntryType.payable:
        return payableBg;
    }
  }

  static IconData iconForType(EntryType type) {
    switch (type) {
      case EntryType.income:
        return Icons.south_west_rounded;
      case EntryType.expense:
        return Icons.north_east_rounded;
      case EntryType.receivable:
        return Icons.schedule_rounded;
      case EntryType.payable:
        return Icons.account_balance_wallet_outlined;
    }
  }

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryGreen,
        brightness: Brightness.light,
        surface: surface,
      ),
      scaffoldBackgroundColor: background,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: border, width: 1.2),
        ),
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: const TextStyle(
          color: textPrimary,
          fontSize: 26,
          fontWeight: FontWeight.w800,
        ),
        titleLarge: const TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: const TextStyle(
          color: textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: const TextStyle(
          color: textPrimary,
          fontSize: 17,
          height: 1.45,
        ),
        bodyMedium: const TextStyle(
          color: textSecondary,
          fontSize: 15,
          height: 1.4,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          side: const BorderSide(color: border, width: 1.5),
          foregroundColor: textPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border, width: 1.3),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border, width: 1.3),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primaryGreen, width: 2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        height: 74,
        indicatorColor: incomeBg,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? primaryGreen : textSecondary,
          );
        }),
      ),
    );
  }
}
