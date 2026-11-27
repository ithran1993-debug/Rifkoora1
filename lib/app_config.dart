import 'dart:core';
import 'dart:core' as core;
import 'package:flutter/material.dart';

class AppConfig {
  static const String baseUrl = 'https://rifkoora.pages.dev/';
  static const String proxyBaseUrl = 'https://rifgoal-proxy.ithran1993.workers.dev';
  static const String dataUrl = '$proxyBaseUrl/';

  static const Color primaryBlue = Color(0xFF2563EB);
  static const Color lightBlue = Color(0xFF3B82F6);
  static const Color softBlue = Color(0xFFDBEAFE);
  static const Color pageBg = Color(0xFFF5F7FA);
  static const Color borderColor = Color(0xFFE2E8F0);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  static const core.Map<String, String> imageHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://www.365scores.com/',
  };
}
