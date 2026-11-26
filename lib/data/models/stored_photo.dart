/// A photo in the cloud file storage (FR-5).
///
/// [url] is what the app shows; [path] is the file's place in the bucket,
/// kept next to the URL in Firestore so the file can be deleted later
/// (the URL alone isn't enough for that).
class StoredPhoto {
  const StoredPhoto({required this.url, required this.path});

  final String url;
  final String path;

  @override
  bool operator ==(Object other) =>
      other is StoredPhoto && other.url == url && other.path == path;

  @override
  int get hashCode => Object.hash(url, path);

  @override
  String toString() => 'StoredPhoto($path)';
}
