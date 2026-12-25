import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gplx_tuhoc/game/car.dart';
import 'package:gplx_tuhoc/game/city_session.dart';
import 'package:gplx_tuhoc/game/course_session.dart';
import 'package:gplx_tuhoc/game/haul_session.dart';
import 'package:gplx_tuhoc/game/live_state.dart';
import 'package:gplx_tuhoc/game/session.dart';
import 'package:gplx_tuhoc/game/world_recorder.dart';

void main() {
  test('ghi được cảnh tĩnh và trạng thái của cả ba chế độ', () {
    final sessions = <DriveSession>[
      CourseSession(transmission: Transmission.automatic),
      CitySession(transmission: Transmission.automatic),
      HaulSession(Job.offers(0, 0).first),
    ];
    // Đặt GHI_CANH=<thư mục> để xuất mẫu cho tool/real_view.
    final out = Platform.environment['GHI_CANH'];
    for (final (session, props) in [
      (sessions[0], ['tree', 'board', 'plate']),
      (sessions[1], ['house', 'tree', 'palm', 'bush', 'pole', 'speed']),
      (sessions[2], ['house', 'warehouse', 'gantry', 'palm', 'speed']),
    ]) {
      final text = WorldRecorder.encode(session);
      final world = jsonDecode(text) as Map<String, dynamic>;
      expect(world['mode'], session.worldName);
      expect((world['props'] as Map).keys, containsAll(props));
      for (final kind in ['ground', 'solid']) {
        final size = kind == 'ground' ? 6 : 9;
        for (final group in world[kind] as List) {
          expect((group['p'] as List).length % size, 0);
        }
      }
      expect(world['ground'], isNotEmpty);
      final live = LiveState.encode(session);
      expect((jsonDecode(live) as Map)['car'], hasLength(14));
      if (out != null) {
        File('$out/${session.worldName}.json').writeAsStringSync(text);
        File('$out/${session.worldName}.live.json').writeAsStringSync(live);
      }
    }
  });
}
