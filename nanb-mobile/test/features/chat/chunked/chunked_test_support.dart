import 'dart:async';

import 'package:mocktail/mocktail.dart';
import 'package:nanb_chat/core/models/api_error.dart';
import 'package:nanb_chat/core/network/api_client.dart';
import 'package:nanb_chat/features/chat/services/media_chunk_source.dart';

class MockApi extends Mock implements ApiClient {}

/// A file whose bytes live in memory.
class BytesSource implements MediaChunkSource {
  BytesSource(this._bytes, {int? claimedLength})
      : _claimed = claimedLength ?? _bytes.length;

  final List<int> _bytes;
  final int _claimed;
  bool released = false;

  @override
  Future<int> length() async => _claimed;

  @override
  Future<List<int>> read(int start, int end) async =>
      _bytes.sublist(start, end);

  @override
  Future<void> release() async => released = true;
}

/// Collects everything written to it.
class ListSink implements StreamSink<List<int>> {
  ListSink(this.out);
  final List<int> out;

  @override
  void add(List<int> event) => out.addAll(event);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final e in stream) {
      add(e);
    }
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> get done async {}
}

/// Stands in for the media endpoints: stores uploaded blobs by id and serves
/// them back, without any network.
class FakeMediaServer {
  FakeMediaServer(this.api) {
    when(() => api.initMediaUpload(
          sha256: any(named: 'sha256'),
          sizeBytes: any(named: 'sizeBytes'),
          mimeType: any(named: 'mimeType'),
          ttlSeconds: any(named: 'ttlSeconds'),
          authorizedAccountIds: any(named: 'authorizedAccountIds'),
        )).thenAnswer((inv) async {
      initMimes.add(inv.namedArguments[#mimeType] as String);
      initAudiences
          .add(inv.namedArguments[#authorizedAccountIds] as List<String>?);
      final id = 'obj-${++_next}';
      return MediaUploadInit(
        mediaId: id,
        uploadUrl: 'up://$id',
        uploadExpiry: DateTime.utc(2030),
      );
    });
    when(() => api.putBytesToUrl(
          url: any(named: 'url'),
          bytes: any(named: 'bytes'),
          mimeType: any(named: 'mimeType'),
        )).thenAnswer((inv) async {
      final url = inv.namedArguments[#url] as String;
      if (failPutNumber != null && ++_puts == failPutNumber) {
        throw const ApiError(
          code: 'boom',
          message: 'upload rejected',
          statusCode: 500,
        );
      }
      blobs[url.substring('up://'.length)] =
          List<int>.from(inv.namedArguments[#bytes] as List<int>);
    });
    when(() => api.getMedia(any())).thenAnswer((inv) async {
      getMediaCalls++;
      return MediaDownload(
        downloadUrl: 'down://${inv.positionalArguments.first}',
        downloadExpiry: DateTime.utc(2030),
        mimeType: 'application/octet-stream',
        sizeBytes: 0,
      );
    });
    when(() => api.getBytesFromUrl(any())).thenAnswer((inv) async {
      if (failDownloadNumber != null &&
          ++_downloads == failDownloadNumber) {
        throw const ApiError(
          code: 'boom',
          message: 'download failed',
          statusCode: 500,
        );
      }
      return blobs[(inv.positionalArguments.first as String)
          .substring('down://'.length)]!;
    });
  }

  final ApiClient api;
  final Map<String, List<int>> blobs = {};
  final List<String> initMimes = [];
  final List<List<String>?> initAudiences = [];
  int _next = 0;
  int _puts = 0;
  int _downloads = 0;
  int getMediaCalls = 0;

  /// 1-based index of the PUT that should fail (once), or null.
  int? failPutNumber;

  /// 1-based index of the download that should fail (once), or null.
  int? failDownloadNumber;

  int get objectCount => blobs.length;
}
