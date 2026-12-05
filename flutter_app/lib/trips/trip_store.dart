import 'dart:convert';

import 'package:flutter/services.dart';

import 'trip_record.dart';

const _channel = MethodChannel('rallynav/trips');

class TripStore {
  const TripStore();
  Future<void> write(TripRecord record) => _channel.invokeMethod('put', {
    'id': record.stats.id,
    'summary': jsonEncode(record.stats.toMap()),
    'samples': jsonEncode(record.samples.map((p) => p.toList()).toList()),
  });
  Future<List<TripStats>> list() async {
    final list = await _channel.invokeListMethod<String>('list') ?? [];
    return list.map((s) => TripStats.fromMap(jsonDecode(s))).toList();
  }
  Future<TripRecord?> get(int id) async {
    final data = await _channel.invokeMapMethod<String, String>('get', id);
    if (data == null) return null;
    return TripRecord(TripStats.fromMap(jsonDecode(data['summary']!)),
      (jsonDecode(data['samples']!) as List).map((p) => TripSample.fromList(p)).toList(),
    );
  }
  Future<void> delete(int id) => _channel.invokeMethod('delete', id);
  Future<bool> loadChime() async => await _channel.invokeMethod<bool>('getChime') ?? false;
  Future<void> saveChime(bool enabled) => _channel.invokeMethod('setChime', enabled);
  Future<void> sound(bool active) => _channel.invokeMethod('sound', active);
}
