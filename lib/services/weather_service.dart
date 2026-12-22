import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class WeatherData {
  final String city;
  final double tempC;
  final String condition;
  final String description;
  final double humidity;
  final double windSpeed;
  final bool isRaining;
  final bool isStormy;

  WeatherData({
    required this.city,
    required this.tempC,
    required this.condition,
    required this.description,
    required this.humidity,
    required this.windSpeed,
    required this.isRaining,
    required this.isStormy,
  });

  String get summary {
    final temp = tempC.round();
    String emoji;
    if (isStormy) emoji = '⛈️';
    else if (isRaining) emoji = '🌧️';
    else if (condition.toLowerCase().contains('cloud')) emoji = '☁️';
    else emoji = '☀️';
    return '$emoji ${temp}°C, $description. Humidity: ${humidity.round()}%';
  }

  String get advice {
    if (isStormy) return '⚠️ Storm alert! Avoid outdoor activities if possible.';
    if (isRaining) return '🌂 Take an umbrella today!';
    if (tempC > 35) return '🥵 Very hot today. Stay hydrated and avoid midday sun.';
    if (tempC < 15) return '🧥 Cool today. Dress warmly.';
    return '✅ Good weather today.';
  }
}

class WeatherService {
  static const String _apiKey = String.fromEnvironment('WEATHER_API_KEY');
  static const String _baseUrl = 'https://api.openweathermap.org/data/2.5/weather';

  static WeatherData? _cachedWeather;
  static DateTime? _lastFetched;

  static Future<WeatherData?> fetchWeather({String? city}) async {
    // Return cached if less than 1 hour old
    if (_cachedWeather != null && _lastFetched != null &&
        DateTime.now().difference(_lastFetched!).inMinutes < 60) {
      return _cachedWeather;
    }

    String weatherCity = city ?? 'Dhaka';
    if (city == null) {
      try {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null) {
          final doc = await FirebaseFirestore.instance
              .collection('users').doc(uid).get();
          final homeLocation = doc.data()?['homeLocation'] as String?;
          if (homeLocation != null && homeLocation.isNotEmpty) {
            weatherCity = homeLocation.contains(',')
                ? homeLocation.split(',').last.trim()
                : homeLocation.trim();
          }
        }
      } catch (e) {
        debugPrint('Error getting home location: $e');
      }
    }

    debugPrint('🌤️ Fetching weather for: $weatherCity');

    try {
      final response = await http.get(
        Uri.parse('$_baseUrl?q=$weatherCity,BD&appid=$_apiKey&units=metric'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final weather = _parse(data);
        _cachedWeather = weather;
        _lastFetched = DateTime.now();
        debugPrint('🌤️ Weather fetched: ${weather.summary}');
        return weather;
      } else if (response.statusCode == 404) {
        return await fetchWeather(city: 'Dhaka');
      }
    } catch (e) {
      debugPrint('🌤️ Weather error: $e');
    }
    return null;
  }

  static WeatherData _parse(Map<String, dynamic> data) {
    final main = data['main'];
    final weather = (data['weather'] as List).first;
    final wind = data['wind'];
    final condition = weather['main'] as String;
    return WeatherData(
      city: data['name'] as String,
      tempC: (main['temp'] as num).toDouble(),
      condition: condition,
      description: weather['description'] as String,
      humidity: (main['humidity'] as num).toDouble(),
      windSpeed: (wind['speed'] as num).toDouble(),
      isRaining: condition.toLowerCase().contains('rain') ||
          condition.toLowerCase().contains('drizzle'),
      isStormy: condition.toLowerCase().contains('thunderstorm') ||
          condition.toLowerCase().contains('tornado'),
    );
  }

  // Morning weather check — called by notification service
  static Future<void> runMorningWeatherCheck(String uid) async {
    // Check if weather is enabled
    final userDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    final weatherEnabled = userDoc.data()?['weatherEnabled'] ?? true;
    if (!weatherEnabled) return;

    final weather = await fetchWeather();
    if (weather == null) return;

    if (weather.isStormy || weather.isRaining || weather.tempC > 38) {
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .collection('notification_history')
          .add({
        'title': '🌤️ Today\'s Weather — ${weather.city}',
        'body': '${weather.summary}\n${weather.advice}',
        'timestamp': FieldValue.serverTimestamp(),
        'read': false,
      });
    }
  }

  // For AI chat context
  static Future<String> getWeatherContext() async {
    final weather = await fetchWeather();
    if (weather == null) return 'Weather data unavailable.';
    return '''TODAY\'S WEATHER (${weather.city}):
- Temperature: ${weather.tempC.round()}°C
- Condition: ${weather.description}
- Humidity: ${weather.humidity.round()}%
- Rain: ${weather.isRaining ? 'YES - remind user to take umbrella' : 'No'}
- Storm: ${weather.isStormy ? 'YES - warn user' : 'No'}
- Advice: ${weather.advice}''';
  }
}