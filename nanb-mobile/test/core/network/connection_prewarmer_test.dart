import 'package:flutter_test/flutter_test.dart';
import 'package:nanb_chat/core/network/connection_prewarmer.dart';

void main() {
  test('a plain https server is eligible', () {
    expect(
      ConnectionPrewarmer.isEligible(
          torActive: false, baseUrl: 'https://nanb.link'),
      isTrue,
    );
  });

  test('nothing is warmed directly when Tor carries the traffic', () {
    expect(
      ConnectionPrewarmer.isEligible(
          torActive: true, baseUrl: 'https://nanb.link'),
      isFalse,
    );
  });

  test('an onion address is never warmed directly', () {
    expect(
      ConnectionPrewarmer.isEligible(
          torActive: false, baseUrl: 'http://abcdefghijklmnop.onion'),
      isFalse,
    );
  });

  test('a malformed server url is not eligible', () {
    expect(
      ConnectionPrewarmer.isEligible(torActive: false, baseUrl: 'not a url'),
      isFalse,
    );
  });

  test('a non-http scheme is not eligible', () {
    expect(
      ConnectionPrewarmer.isEligible(
          torActive: false, baseUrl: 'ftp://nanb.link'),
      isFalse,
    );
  });
}
