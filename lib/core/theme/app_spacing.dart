import 'package:flutter/material.dart';

class AppSpacing {
  AppSpacing._();

  static const double xxs = 2.0;
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
  static const double xxxl = 32.0;

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0);
  static const EdgeInsets cardPadding = EdgeInsets.all(14.0);
  static const EdgeInsets compactCardPadding = EdgeInsets.all(10.0);
  static const EdgeInsets dialogPadding = EdgeInsets.all(20.0);

  // Convenient radius aliases
  static const double cardRadius = AppRadii.card;
  static const double radiusSm = AppRadii.sm;
  static const double radiusMd = AppRadii.md;
  static const double radiusLg = AppRadii.container;
  static const double radiusCard = AppRadii.card;
  static const double radiusContainer = AppRadii.container;
  static const double radiusSheet = AppRadii.sheet;
  static const double radiusFull = AppRadii.full;
}

class AppRadii {
  AppRadii._();

  static const double sm = 6.0;
  static const double md = 8.0;
  static const double card = 12.0;       // 12px standard card radius
  static const double container = 16.0;  // 16px large container radius
  static const double sheet = 20.0;
  static const double full = 999.0;

  static const BorderRadius roundedCard = BorderRadius.all(Radius.circular(card));
  static const BorderRadius roundedContainer = BorderRadius.all(Radius.circular(container));
  static const BorderRadius roundedSheet = BorderRadius.vertical(top: Radius.circular(sheet));
  static const BorderRadius roundedFull = BorderRadius.all(Radius.circular(full));
}

class AppShadows {
  AppShadows._();

  static const List<BoxShadow> subtle = [
    BoxShadow(
      color: Color.fromRGBO(15, 23, 42, 0.04),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> card = [
    BoxShadow(
      color: Color.fromRGBO(15, 23, 42, 0.05),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
    BoxShadow(
      color: Color.fromRGBO(15, 23, 42, 0.02),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  static const List<BoxShadow> elevated = [
    BoxShadow(
      color: Color.fromRGBO(40, 96, 56, 0.20),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];
}
