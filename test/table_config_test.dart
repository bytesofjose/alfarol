import 'package:flutter_test/flutter_test.dart';
import 'package:alfarol/settings.dart';

void main() {
  group('TableConfig defaults', () {
    test('constructor defaults', () {
      final cfg = TableConfig();
      expect(cfg.display, 'table');
      expect(cfg.pagination, 'infinite');
      expect(cfg.pageSize, 50);
      expect(cfg.density, 'default');
      expect(cfg.showHeader, isTrue);
      expect(cfg.hoverHighlight, isTrue);
      expect(cfg.alternateRows, isFalse);
      expect(cfg.rowBorders, isTrue);
      expect(cfg.columnBorders, isFalse);
      expect(cfg.autoFit, isTrue);
      expect(cfg.groupByAlbum, isFalse);
      expect(cfg.columns, [
        'index', 'cover', 'title', 'artist', 'album', 'year', 'genre',
        'added', 'format', 'bitrate', 'duration', 'liked', 'more',
      ]);
      expect(cfg.sortColumn, 'none');
      expect(cfg.sortAsc, isTrue);
      expect(cfg.thumb, 'big');
      expect(cfg.manualWidths, isEmpty);
      expect(cfg.widths['index'], 36);
      expect(cfg.widths['title'], 220);
      expect(cfg.widths['codec'], 70);
      expect(cfg.widths['more'], 48);
    });

    test('fromJson of empty map pins current fallbacks', () {
      final cfg = TableConfig.fromJson({});
      expect(cfg.display, 'table');
      expect(cfg.pagination, 'infinite');
      expect(cfg.pageSize, 50);
      expect(cfg.density, 'default');
      expect(cfg.showHeader, isTrue);
      expect(cfg.columns, [
        'index', 'cover', 'title', 'artist', 'album', 'year', 'format',
        'bitrate', 'duration', 'liked',
      ]);
      expect(cfg.widths, isEmpty);
      expect(cfg.manualWidths, isEmpty);
      expect(cfg.sortColumn, 'none');
      expect(cfg.sortAsc, isTrue);
      expect(cfg.thumb, 'big');
    });
  });

  group('TableConfig serialization', () {
    test('toJson exposes exactly the persisted keys', () {
      expect(TableConfig().toJson().keys.toSet(), {
        'display', 'pagination', 'pageSize', 'density', 'showHeader',
        'hoverHighlight', 'alternateRows', 'rowBorders', 'columnBorders',
        'autoFit', 'groupByAlbum', 'columns', 'sortColumn', 'sortAsc',
        'widths', 'manualWidths', 'thumb',
      });
    });

    test('toJson then fromJson round-trips every field', () {
      final original = TableConfig(
        display: 'grid',
        pagination: 'paged',
        pageSize: 25,
        density: 'compact',
        showHeader: false,
        hoverHighlight: false,
        alternateRows: true,
        rowBorders: false,
        columnBorders: true,
        autoFit: false,
        groupByAlbum: true,
        columns: ['title', 'added'],
        sortColumn: 'added',
        sortAsc: false,
        widths: {'title': 300.0, 'added': 96.5},
        manualWidths: ['title'],
        thumb: 'small',
      );
      final restored = TableConfig.fromJson(original.toJson());
      expect(restored.display, original.display);
      expect(restored.pagination, original.pagination);
      expect(restored.pageSize, original.pageSize);
      expect(restored.density, original.density);
      expect(restored.showHeader, original.showHeader);
      expect(restored.hoverHighlight, original.hoverHighlight);
      expect(restored.alternateRows, original.alternateRows);
      expect(restored.rowBorders, original.rowBorders);
      expect(restored.columnBorders, original.columnBorders);
      expect(restored.autoFit, original.autoFit);
      expect(restored.groupByAlbum, original.groupByAlbum);
      expect(restored.columns, original.columns);
      expect(restored.sortColumn, original.sortColumn);
      expect(restored.sortAsc, original.sortAsc);
      expect(restored.widths, original.widths);
      expect(restored.manualWidths, original.manualWidths);
      expect(restored.thumb, original.thumb);
    });

    test('pageSize is clamped to 10..200 on load', () {
      expect(TableConfig.fromJson({'pageSize': 5}).pageSize, 10);
      expect(TableConfig.fromJson({'pageSize': 10}).pageSize, 10);
      expect(TableConfig.fromJson({'pageSize': 42}).pageSize, 42);
      expect(TableConfig.fromJson({'pageSize': 200}).pageSize, 200);
      expect(TableConfig.fromJson({'pageSize': 500}).pageSize, 200);
      expect(TableConfig.fromJson({'pageSize': 33.9}).pageSize, 33);
    });

    test('widths convert numbers to double and null to 48', () {
      final cfg = TableConfig.fromJson({
        'widths': {'title': 220, 'artist': null, 'year': 52.5},
      });
      expect(cfg.widths['title'], 220.0);
      expect(cfg.widths['title'], isA<double>());
      expect(cfg.widths['artist'], 48.0);
      expect(cfg.widths['year'], 52.5);
    });
  });
}
