import 'package:flutter/material.dart';

/// Design tokens shared by SmartLogic and BoardMaster.
///
/// Both apps used to hardcode raw `Colors.blueAccent` / `Colors.greenAccent`
/// all over their widgets, which is why the two looked unrelated. Everything
/// visual now comes from here.

// ---------------------------------------------------------------------------
// Palette
// ---------------------------------------------------------------------------
const Color backgroundColor = Color(0xFF14161A); // app background
const Color surfaceColor = Color(0xFF1C1F26); // cards, app bar
const Color surfaceHighColor = Color(0xFF242833); // raised cards, dialogs
const Color darkColor = surfaceColor; // kept: widely used name

const Color primaryColor = Color(0xFF3DDC97); // brand green, actions
const Color accentColor = Color(0xFF4EA8FF); // information, links
const Color warningColor = Color(0xFFFFB13D);

const Color whiteColor = Color(0xFFF2F4F8);
const Color whiteColor2 = Color(0xFF9BA3B4); // secondary text
const Color greyColor = Color(0xFF39404E); // borders
const Color darkGreyColor = Color(0xFF2A303C); // input fills

const Color redColor = Color(0xFFFF5C6C);
const Color greenColor = Color(0xFF3DDC97);

/// Colour for a pass/fail state, used by results, diagnostics and board status.
Color statusColor(bool ok) => ok ? greenColor : redColor;

// ---------------------------------------------------------------------------
// Spacing and shape
// ---------------------------------------------------------------------------
abstract class Insets {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract class Corners {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 24;

  static BorderRadius get smRadius => BorderRadius.circular(sm);
  static BorderRadius get mdRadius => BorderRadius.circular(md);
  static BorderRadius get lgRadius => BorderRadius.circular(lg);
}

/// Breakpoint used to decide between the phone and the tablet layout.
const double kTabletBreakpoint = 720;

bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kTabletBreakpoint;

/// A card decoration used for every panel in both apps.
BoxDecoration panelDecoration({Color? border, Color? fill, double radius = Corners.md}) {
  return BoxDecoration(
    color: fill ?? surfaceColor,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: border ?? greyColor.withValues(alpha: 0.6)),
  );
}

// ---------------------------------------------------------------------------
// Theme
// ---------------------------------------------------------------------------
ThemeData buildDarkTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);

  final colorScheme = ColorScheme.fromSeed(
    seedColor: primaryColor,
    brightness: Brightness.dark,
  ).copyWith(
    primary: primaryColor,
    onPrimary: backgroundColor,
    secondary: accentColor,
    onSecondary: backgroundColor,
    surface: surfaceColor,
    onSurface: whiteColor,
    error: redColor,
    onError: whiteColor,
  );

  return base.copyWith(
    colorScheme: colorScheme,
    scaffoldBackgroundColor: backgroundColor,
    canvasColor: backgroundColor,
    dividerColor: greyColor,
    // Text scales with the system setting, so sizes are left to the widgets
    // rather than being derived from screen width like they used to be.
    textTheme: base.textTheme.apply(
      bodyColor: whiteColor,
      displayColor: whiteColor,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: surfaceColor,
      foregroundColor: whiteColor,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: whiteColor,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: surfaceColor,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: Corners.mdRadius,
        side: BorderSide(color: greyColor.withValues(alpha: 0.6)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surfaceHighColor,
      shape: RoundedRectangleBorder(borderRadius: Corners.lgRadius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: darkGreyColor,
      labelStyle: const TextStyle(color: whiteColor2),
      hintStyle: const TextStyle(color: whiteColor2),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Insets.md,
        vertical: Insets.md,
      ),
      border: OutlineInputBorder(
        borderRadius: Corners.smRadius,
        borderSide: const BorderSide(color: greyColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: Corners.smRadius,
        borderSide: const BorderSide(color: greyColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: Corners.smRadius,
        borderSide: const BorderSide(color: primaryColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: Corners.smRadius,
        borderSide: const BorderSide(color: redColor),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: Corners.smRadius,
        borderSide: const BorderSide(color: redColor, width: 2),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: backgroundColor,
        disabledBackgroundColor: greyColor,
        disabledForegroundColor: whiteColor2,
        elevation: 0,
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: Insets.md,
        ),
        shape: RoundedRectangleBorder(borderRadius: Corners.smRadius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        // 48dp is the minimum comfortable touch target.
        minimumSize: const Size(0, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: whiteColor,
        side: const BorderSide(color: greyColor),
        padding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: Insets.md,
        ),
        shape: RoundedRectangleBorder(borderRadius: Corners.smRadius),
        minimumSize: const Size(0, 48),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primaryColor),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surfaceHighColor,
      selectedColor: primaryColor,
      labelStyle: const TextStyle(color: whiteColor),
      secondaryLabelStyle: const TextStyle(color: backgroundColor),
      side: BorderSide(color: greyColor.withValues(alpha: 0.8)),
      shape: RoundedRectangleBorder(borderRadius: Corners.smRadius),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surfaceHighColor,
      contentTextStyle: const TextStyle(color: whiteColor),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: Corners.smRadius),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: primaryColor,
    ),
    listTileTheme: const ListTileThemeData(
      textColor: whiteColor,
      iconColor: whiteColor2,
    ),
  );
}
