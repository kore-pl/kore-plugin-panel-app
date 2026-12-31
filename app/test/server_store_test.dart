import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kore_app/src/core/models.dart';
import 'package:kore_app/src/core/server_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SharedPrefsServerStore> makeStore() async =>
      SharedPrefsServerStore(await SharedPreferences.getInstance());

  test('校验编号、名称与地址', () {
    expect(ServerConfig.validateId('home-1'), isNull);
    expect(ServerConfig.validateId('Home'), isNotNull);
    expect(ServerConfig.validateId('-bad'), isNotNull);
    expect(ServerConfig.validateId('a' * 33), isNotNull);
    expect(ServerConfig.validateLabel(''), isNotNull);
    expect(ServerConfig.validateLabel('a' * 65), isNotNull);
    expect(ServerConfig.validateBaseUrl('http://127.0.0.1:8787/'), isNull);
    expect(ServerConfig.validateBaseUrl('ftp://127.0.0.1'), isNotNull);
    expect(
      ServerConfig.validateBaseUrl('http://user:pass@127.0.0.1'),
      isNotNull,
    );
    expect(ServerConfig.validateBaseUrl('192.168.1.1'), isNotNull);
    expect(
      normalizeBaseUrl('HTTP://Example.COM:8787///'),
      'http://example.com:8787',
    );
    expect(originOf('https://example.com:443/'), 'https://example.com');
  });

  test('baseUrl 仅允许完整 origin，拒绝路径与非 ASCII 域名', () {
    for (final bad in [
      'https://h/k1',
      'https://h/k1?a=1',
      'https://h/#/x',
      'http://例え.jp',
      'http://%E4%BE%8B.jp',
    ]) {
      expect(ServerConfig.validateBaseUrl(bad), isNotNull, reason: bad);
    }
    expect(ServerConfig.validateBaseUrl('http://例え.jp'), contains('punycode'));
    expect(normalizeBaseUrl('http://[::1]:8787'), 'http://[::1]:8787');
    expect(originOf('http://[::1]:8787'), 'http://[::1]:8787');
    expect(originOf('http://bad/path'), isEmpty);
  });

  test('按 origin 判重并自愈损坏条目', () async {
    final store = await makeStore();
    await store.add(
      const ServerConfig(id: 's1', label: '一', baseUrl: 'https://h'),
    );
    await expectLater(
      store.add(
        const ServerConfig(id: 's2', label: '二', baseUrl: 'https://h/k2'),
      ),
      throwsA(isA<FormatException>()),
    );
    SharedPreferences.setMockInitialValues({
      ServerStore.serversKey: jsonEncode([
        {'id': 's1', 'label': '正常', 'baseUrl': 'http://127.0.0.1:8787'},
        {'id': 's2', 'label': '路径', 'baseUrl': 'http://127.0.0.1:8788/x'},
        {'id': 'BAD', 'label': '坏编号', 'baseUrl': 'http://127.0.0.1:8789'},
      ]),
    });
    final loaded = await (await makeStore()).loadServers();
    expect(loaded.map((item) => item.id), ['s1']);
  });

  test('增删改与激活持久化到 SharedPreferences', () async {
    final store = await makeStore();
    final added = await store.add(
      const ServerConfig(
        id: 's1',
        label: '主机一',
        baseUrl: 'HTTP://127.0.0.1:8787/',
      ),
    );
    expect(added.single.baseUrl, 'http://127.0.0.1:8787');
    expect(await store.setActive('s1'), 's1');

    final reloaded = await makeStore();
    expect((await reloaded.loadServers()).single.label, '主机一');
    expect(await reloaded.loadActiveId(), 's1');

    await reloaded.update('s1', label: '家里主机', baseUrl: 'http://10.0.0.2:8787');
    final afterUpdate = await makeStore();
    expect((await afterUpdate.loadServers()).single.label, '家里主机');

    await afterUpdate.add(
      const ServerConfig(
        id: 's2',
        label: '主机二',
        baseUrl: 'http://10.0.0.3:8787',
      ),
    );
    await afterUpdate.remove('s1');
    final finalServers = await (await makeStore()).loadServers();
    expect(finalServers.map((item) => item.id), ['s2']);
  });

  test('拒绝重复地址、重复编号与超过 20 台', () async {
    final store = await makeStore();
    await store.add(
      const ServerConfig(
        id: 's1',
        label: '一',
        baseUrl: 'http://127.0.0.1:8787',
      ),
    );
    await expectLater(
      store.add(
        const ServerConfig(
          id: 's2',
          label: '二',
          baseUrl: 'http://127.0.0.1:8787/',
        ),
      ),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      store.add(
        const ServerConfig(
          id: 's1',
          label: '三',
          baseUrl: 'http://127.0.0.1:8788',
        ),
      ),
      throwsA(isA<FormatException>()),
    );
    for (var i = 2; i <= 20; i++) {
      await store.add(
        ServerConfig(
          id: 's$i',
          label: '服务器$i',
          baseUrl: 'http://10.0.0.$i:8787',
        ),
      );
    }
    await expectLater(
      store.add(
        const ServerConfig(
          id: 'x21',
          label: '超了',
          baseUrl: 'http://10.0.1.1:8787',
        ),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('损坏的 JSON 不影响启动', () async {
    SharedPreferences.setMockInitialValues({
      ServerStore.serversKey: '{not-json',
      ServerStore.activeKey: 's1',
    });
    expect(await (await makeStore()).loadServers(), isEmpty);
  });
}
