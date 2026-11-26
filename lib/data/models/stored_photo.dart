/// A photo of a record (FR-5): in the cloud file storage, or — when it was
/// taken offline — still waiting on the device to be uploaded.
///
/// [url] is what the app shows; [path] is the file's place in the bucket,
/// kept next to the URL in Firestore so the file can be deleted later
/// (the URL alone isn't enough for that).
///
/// A photo added offline gets its final [path] at once and the URL
/// `pending:<path>`; the app shows it from the device, and the photo sync
/// replaces the URL with the real one after uploading.
class StoredPhoto {
  const StoredPhoto({required this.url, required this.path});

  /// A photo waiting on the device for upload to [path].
  const StoredPhoto.pending(this.path) : url = '$pendingScheme$path';

  static const pendingScheme = 'pending:';

  /// Folder (in the app support dir) with photos waiting for upload,
  /// laid out like the bucket: `pending_photos/users/<uid>/<folder>/…`.
  static const pendingFolder = 'pending_photos';

  final String url;
  final String path;

  /// Taken offline, not uploaded yet.
  bool get isPending => url.startsWith(pendingScheme);

  /// The bucket path behind a `pending:` URL, or `null` for a real URL.
  static String? pendingPathOf(String url) => url.startsWith(pendingScheme)
      ? url.substring(pendingScheme.length)
      : null;

  @override
  bool operator ==(Object other) =>
      other is StoredPhoto && other.url == url && other.path == path;

  @override
  int get hashCode => Object.hash(url, path);

  @override
  String toString() => 'StoredPhoto($url)';
}
