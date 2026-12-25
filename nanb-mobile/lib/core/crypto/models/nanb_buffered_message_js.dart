import 'dart:js_interop';

/// One entry of `nanbMls.decryptAndInspect(...).buffered`: an application
/// message CoreCrypto held back until the Commit creating its epoch arrived.
extension type NanbBufferedMessageJs._(JSObject _) implements JSObject {
  external JSUint8Array? get plaintext;
  external String? get senderClientId;
}
