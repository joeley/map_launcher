import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:map_launcher/map_launcher.dart';
import 'package:map_launcher/map_launcher_method_channel.dart';
import 'package:map_launcher/map_launcher_platform_interface.dart';

class _HarmonyLauncher extends MethodChannelMapLauncher {
  @override
  MapPlatform get platform => .ohos;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('map_launcher');
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late MapLauncherPlatform previousLauncher;

  setUp(() {
    previousLauncher = MapLauncherPlatform.instance;
    MapLauncherPlatform.instance = _HarmonyLauncher();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'getInstalledMaps') {
        return <String, Object>{
          'installed': ['baidu', 'petal'],
        };
      }
      return null;
    });
  });

  tearDown(() {
    MapLauncherPlatform.instance = previousLauncher;
    messenger.setMockMethodCallHandler(channel, null);
    calls.clear();
  });

  test(
    'discovers only native candidates using the vendor probe links',
    () async {
      final maps = await MapLauncher.getAvailableMaps(MapApp.all);

      expect(calls.single.method, 'getInstalledMaps');
      expect(calls.single.arguments, {
        'baidu': 'baidumap://map',
        'petal': 'maps://navigation',
      });
      expect(
        maps.map((map) => map.map.id),
        unorderedEquals(['baidu', 'petal']),
      );
      expect(maps.every((map) => map.isInstalled), isTrue);
    },
  );

  test(
    'sends the original coordinates to Baidu with one WGS-84 declaration',
    () async {
      final request = MapLauncher.marker(
        LocationCoords(39.9, 116.4, title: '甲 & 乙'),
      );
      await request.show(map: MapApp.baidu);

      expect(calls.single.method, 'launch');
      final url = Uri.parse(calls.single.arguments['url'] as String);
      expect(url.scheme, 'baidumap');
      expect(url.host, 'map');
      expect(url.path, '/marker');
      expect(url.queryParameters, {
        'location': '39.9,116.4',
        'title': '甲 & 乙',
        'content': '甲 & 乙',
        'src': 'com.map_launcher',
        'coord_type': 'wgs84',
      });
      expect(url.queryParametersAll['coord_type'], ['wgs84']);
    },
  );

  test('uses the Petal native link for the saved marker', () async {
    final request = MapLauncher.marker(LocationCoords(48.2, 4.1));
    await request.show(map: MapApp.petal);

    expect(calls.single.method, 'launch');
    final url = Uri.parse(calls.single.arguments['url'] as String);
    expect(url.scheme, 'https');
    expect(url.host, 'www.petalmaps.com');
    expect(url.path, '/place/');
    expect(url.queryParameters, {
      'marker': '48.2,4.1',
      'coordinateType': '0',
      'utm_source': 'map_launcher',
    });
  });

  test('does not supply Android links for unsupported requests', () async {
    final location = LocationCoords(39.9, 116.4);
    final marker = MapLauncher.marker(location);
    final directions = MapLauncher.directions(location);
    expect(marker.getUrl(map: MapApp.amap), isNull);
    expect(marker.getSchemeUrl(map: MapApp.amap), isNull);
    expect(directions.getUrl(map: MapApp.baidu), isNull);
    expect(await directions.getSupportedMaps(MapApp.all), isEmpty);
  });
}
