/// Spaziature del design «Il Tabellone» (base 4).
library;

import 'package:flutter/animation.dart';

const double s2 = 2;
const double s4 = 4;
const double s8 = 8;
const double s12 = 12;
const double s16 = 16;
const double s20 = 20;
const double s24 = 24;
const double s32 = 32;
const double s40 = 40;
const double s48 = 48;
const double s64 = 64;

/// Margine orizzontale di tutte le schermate.
const double screenMargin = s20;

/// Raggi dei token.
const double rXs = 4;
const double rS = 8;
const double rM = 14;
const double rL = 20;
const double rXl = 28;
const double rFull = 999;

/// Durate del movimento.
const Duration motionInstant = Duration(milliseconds: 100);
const Duration motionFast = Duration(milliseconds: 140);
const Duration motionBase = Duration(milliseconds: 200);
const Duration motionMid = Duration(milliseconds: 280);
const Duration motionSheet = Duration(milliseconds: 380);

const Curve easeStandard = Cubic(0.2, 0, 0, 1);
const Curve easeEnter = Cubic(0.05, 0.7, 0.1, 1);
const Curve easeExit = Cubic(0.3, 0, 0.8, 0.15);
