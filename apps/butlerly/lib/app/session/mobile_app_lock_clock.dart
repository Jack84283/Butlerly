import 'dart:ffi';

import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:flutter/foundation.dart';

final class _Timespec extends Struct {
  @Long()
  external int seconds;

  @Long()
  external int nanoseconds;
}

final class _MachTimebase extends Struct {
  @Uint32()
  external int numerator;

  @Uint32()
  external int denominator;
}

AppLockElapsedTime mobileAppLockClock(TargetPlatform platform) {
  try {
    final library = platform == TargetPlatform.android
        ? DynamicLibrary.open('libc.so')
        : DynamicLibrary.process();
    final allocate = library
        .lookupFunction<
          Pointer<Void> Function(Size, Size),
          Pointer<Void> Function(int, int)
        >('calloc');
    final free = library
        .lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('free');
    if (platform == TargetPlatform.android) {
      final getTime = library
          .lookupFunction<
            Int Function(Int, Pointer<_Timespec>),
            int Function(int, Pointer<_Timespec>)
          >('clock_gettime');
      const clockBoottime = 7;
      return () {
        final buffer = allocate(1, sizeOf<_Timespec>());
        if (buffer == nullptr) return null;
        try {
          final value = buffer.cast<_Timespec>();
          if (getTime(clockBoottime, value) != 0) return null;
          return Duration(
            seconds: value.ref.seconds,
            microseconds: value.ref.nanoseconds ~/ 1000,
          );
        } finally {
          free(buffer);
        }
      };
    }

    final getTimebase = library
        .lookupFunction<
          Int Function(Pointer<_MachTimebase>),
          int Function(Pointer<_MachTimebase>)
        >('mach_timebase_info');
    final continuousTime = library
        .lookupFunction<Uint64 Function(), int Function()>(
          'mach_continuous_time',
        );
    final buffer = allocate(1, sizeOf<_MachTimebase>());
    if (buffer == nullptr) return () => null;
    try {
      final info = buffer.cast<_MachTimebase>();
      if (getTimebase(info) != 0 ||
          info.ref.denominator == 0 ||
          info.ref.numerator == 0) {
        return () => null;
      }
      final numerator = info.ref.numerator;
      final denominator = info.ref.denominator;
      return () {
        final ticks = continuousTime();
        if (ticks < 0) return null;
        final nanos =
            (ticks ~/ denominator) * numerator +
            (ticks % denominator) * numerator ~/ denominator;
        return Duration(microseconds: nanos ~/ 1000);
      };
    } finally {
      free(buffer);
    }
  } on ArgumentError {
    // Missing native clock symbols leave an enrolled workspace locked.
    return () => null;
  }
}
