import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/remembered_camera.dart';

class StorageService {
  static const _kRememberedCamera = 'remembered_camera_v1';
  static const _kSavedMediaIds = 'saved_media_ids_v1';
  static const _kThemeMode = 'theme_mode_v1';
  static const _kMuteCountdownCues = 'mute_countdown_cues_v1';
  static const _kCameraWarningBeep = 'camera_warning_beep_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<RememberedCamera?> loadRememberedCamera() async {
    final prefs = await _ensurePrefs();
    final raw = prefs.getString(_kRememberedCamera);
    if (raw == null || raw.isEmpty) return null;
    try {
      return RememberedCamera.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRememberedCamera(RememberedCamera camera) async {
    final prefs = await _ensurePrefs();
    await prefs.setString(_kRememberedCamera, jsonEncode(camera.toJson()));
  }

  Future<void> forgetRememberedCamera() async {
    final prefs = await _ensurePrefs();
    await prefs.remove(_kRememberedCamera);
  }

  Future<Set<String>> loadSavedMediaIds() async {
    final prefs = await _ensurePrefs();
    return (prefs.getStringList(_kSavedMediaIds) ?? const []).toSet();
  }

  Future<void> addSavedMediaId(String id) async {
    final prefs = await _ensurePrefs();
    final current = (prefs.getStringList(_kSavedMediaIds) ?? const []).toSet();
    current.add(id);
    await prefs.setStringList(_kSavedMediaIds, current.toList());
  }

  Future<ThemeMode> loadThemeMode() async {
    final prefs = await _ensurePrefs();
    final value = prefs.getString(_kThemeMode);
    return switch (value) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark, // Dark-first default
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final prefs = await _ensurePrefs();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await prefs.setString(_kThemeMode, value);
  }

  Future<bool> loadMuteCountdownCues() async {
    final prefs = await _ensurePrefs();
    return prefs.getBool(_kMuteCountdownCues) ?? false;
  }

  Future<void> saveMuteCountdownCues(bool mute) async {
    final prefs = await _ensurePrefs();
    await prefs.setBool(_kMuteCountdownCues, mute);
  }

  Future<bool> loadCameraWarningBeep() async {
    final prefs = await _ensurePrefs();
    return prefs.getBool(_kCameraWarningBeep) ?? false;
  }

  Future<void> saveCameraWarningBeep(bool enabled) async {
    final prefs = await _ensurePrefs();
    await prefs.setBool(_kCameraWarningBeep, enabled);
  }
}
