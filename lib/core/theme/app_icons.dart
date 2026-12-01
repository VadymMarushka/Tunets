// PLATFORM-SPECIFIC CODE: this file contains both Android and Windows variants.
// Blocks are marked with "Android (Material 3)" / "Windows (Fluent)" comments.
// In `isFluent ? a : b` expressions, `a` is the Windows value, `b` the Android one.

import 'package:fluent_ui/fluent_ui.dart' as fl;
import 'package:flutter/material.dart';

import '../platform/platform_style.dart';

/// Icons by meaning: Material Symbols on Android, Fluent icons on Windows.
///
/// Domain glyphs that Fluent has no equivalent for (fish, tackle, weather
/// readings) use the Material set on both platforms.
abstract final class AppIcons {
  static IconData _pick(IconData material, IconData fluent) =>
      PlatformStyle.isFluent ? fluent : material;

  static IconData get home => _pick(Icons.home_outlined, fl.FluentIcons.home);
  static IconData get homeSelected => _pick(Icons.home, fl.FluentIcons.home);
  static IconData get trips =>
      _pick(Icons.article_outlined, fl.FluentIcons.bulleted_list);
  static IconData get tripsSelected =>
      // list_alt has no visibly filled version, so the selected tab
      // (filled icon, like Home and Profile) uses article.
      _pick(Icons.article, fl.FluentIcons.bulleted_list);
  static IconData get profile =>
      _pick(Icons.person_outline, fl.FluentIcons.contact);
  static IconData get profileSelected =>
      _pick(Icons.person, fl.FluentIcons.contact);

  static IconData get add => _pick(Icons.add, fl.FluentIcons.add);
  static IconData get checkCircle =>
      _pick(Icons.check_circle_outline, fl.FluentIcons.completed);
  static IconData get warning =>
      _pick(Icons.error_outline, fl.FluentIcons.warning);
  static IconData get themeMode =>
      _pick(Icons.brightness_6_outlined, fl.FluentIcons.color);
  static IconData get edit => _pick(Icons.edit_outlined, fl.FluentIcons.edit);
  static IconData get delete =>
      _pick(Icons.delete_outline, fl.FluentIcons.delete);
  static IconData get open =>
      _pick(Icons.open_in_new, fl.FluentIcons.open_in_new_window);
  static IconData get save => _pick(Icons.check, fl.FluentIcons.check_mark);
  static IconData get cancel => _pick(Icons.close, fl.FluentIcons.cancel);
  static IconData get back => _pick(Icons.arrow_back, fl.FluentIcons.back);
  static IconData get search => _pick(Icons.search, fl.FluentIcons.search);
  static IconData get calendar =>
      _pick(Icons.calendar_today_outlined, fl.FluentIcons.calendar);
  static IconData get clock =>
      _pick(Icons.schedule_outlined, fl.FluentIcons.clock);
  static IconData get mail => _pick(Icons.mail_outline, fl.FluentIcons.mail);
  static IconData get lock => _pick(Icons.lock_outline, fl.FluentIcons.lock);
  static IconData get synced =>
      _pick(Icons.cloud_done_outlined, fl.FluentIcons.cloud);
  static IconData get offline =>
      _pick(Icons.cloud_off_outlined, fl.FluentIcons.cloud_not_synced);
  static IconData get photo =>
      _pick(Icons.add_photo_alternate_outlined, fl.FluentIcons.photo2_add);
  static IconData get camera =>
      _pick(Icons.photo_camera_outlined, fl.FluentIcons.camera);
  static IconData get gallery =>
      _pick(Icons.photo_library_outlined, fl.FluentIcons.photo_collection);
  static IconData get upload =>
      _pick(Icons.upload_outlined, fl.FluentIcons.upload);
  static IconData get signOut => _pick(Icons.logout, fl.FluentIcons.sign_out);
  static IconData get retry => _pick(Icons.refresh, fl.FluentIcons.refresh);
  static IconData get share =>
      _pick(Icons.share_outlined, fl.FluentIcons.share);
  static IconData get weatherFill =>
      _pick(Icons.cloud_download_outlined, fl.FluentIcons.cloud_download);
  static IconData get location =>
      _pick(Icons.location_on_outlined, fl.FluentIcons.map_pin);
  static IconData get map =>
      _pick(Icons.map_outlined, fl.FluentIcons.map_directions);
  static IconData get error =>
      _pick(Icons.error_outline, fl.FluentIcons.error_badge);
  static IconData get notes =>
      _pick(Icons.notes_outlined, fl.FluentIcons.quick_note);
  static IconData get trophy =>
      _pick(Icons.emoji_events_outlined, fl.FluentIcons.trophy2);
  static IconData get waterBody =>
      _pick(Icons.water_outlined, fl.FluentIcons.globe);

  static const IconData tackle = Icons.phishing;
  static const IconData temperature = Icons.device_thermostat;
  static const IconData pressure = Icons.speed;
  static const IconData wind = Icons.air;
  static const IconData sunrise = Icons.wb_twilight;
  static const IconData sunset = Icons.nights_stay_outlined;
  static const IconData trendUp = Icons.north_east;
  static const IconData trendDown = Icons.south_east;
  static const IconData trendFlat = Icons.east;
  static const IconData skyClear = Icons.wb_sunny_outlined;
  static const IconData skyPartlyCloudy = Icons.wb_cloudy_outlined;
  static const IconData skyCloudy = Icons.cloud_outlined;
  static const IconData skyFog = Icons.foggy;
  static const IconData skyRain = Icons.water_drop_outlined;
  static const IconData skySnow = Icons.ac_unit;
  static const IconData skyStorm = Icons.thunderstorm_outlined;
  static const IconData weight = Icons.scale_outlined;
  static const IconData visibility = Icons.visibility_outlined;
  static const IconData visibilityOff = Icons.visibility_off_outlined;
}
