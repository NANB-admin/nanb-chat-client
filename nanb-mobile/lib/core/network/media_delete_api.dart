/// Removing an uploaded media object before it expires. Separate from
/// `ApiClient` so only callers that delete media depend on it.
abstract interface class MediaDeleteApi {
  /// Deletes an object this account uploaded. Deleting one already gone succeeds.
  Future<void> deleteMedia(String mediaId);
}
