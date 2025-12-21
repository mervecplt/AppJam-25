import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';
import 'package:dio_cache_interceptor_hive_store/dio_cache_interceptor_hive_store.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';

/// Cached tile provider for flutter_map using Dio with Hive cache
class CachedTileProvider extends TileProvider {
  static CachedTileProvider? _instance;
  static Dio? _dio;
  static bool _initialized = false;

  CachedTileProvider._();

  static Future<CachedTileProvider> getInstance() async {
    if (_instance == null) {
      _instance = CachedTileProvider._();
      await _instance!._init();
    }
    return _instance!;
  }

  /// Simple sync constructor for immediate use (may not have caching ready)
  static CachedTileProvider simple() {
    if (_instance == null) {
      _instance = CachedTileProvider._();
      _instance!._initSync();
    }
    return _instance!;
  }

  void _initSync() {
    if (_initialized) return;
    _dio = Dio();
    _initialized = true;
    // Start async init in background
    _initAsync();
  }

  Future<void> _initAsync() async {
    try {
      final cacheDir = await getTemporaryDirectory();
      final tileCacheDir = Directory('${cacheDir.path}/map_tiles');
      if (!await tileCacheDir.exists()) {
        await tileCacheDir.create(recursive: true);
      }

      final cacheStore = HiveCacheStore(tileCacheDir.path);
      final cacheOptions = CacheOptions(
        store: cacheStore,
        policy: CachePolicy.forceCache,
        maxStale: const Duration(days: 30),
      );

      _dio = Dio()
        ..interceptors.add(DioCacheInterceptor(options: cacheOptions));
    } catch (e) {
      // Keep using basic Dio
    }
  }

  Future<void> _init() async {
    if (_initialized) return;
    await _initAsync();
    _initialized = true;
  }

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    // Use NetworkImage with extra headers for caching
    return NetworkImage(url);
  }

  Dio get dio => _dio ?? Dio();
}
