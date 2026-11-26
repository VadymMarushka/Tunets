import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../services/photo_cache.dart';

/// A photo from the cloud storage, shown from the device cache
/// ([PhotoCache]) so it also shows offline once it has been seen.
///
/// [placeholder] is shown while the file loads and when it can't be loaded
/// (offline and not cached yet).
class CachedPhoto extends StatefulWidget {
  const CachedPhoto({
    super.key,
    required this.url,
    required this.placeholder,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.semanticLabel,
  });

  final String url;
  final Widget placeholder;
  final double? width;
  final double? height;
  final BoxFit fit;
  final String? semanticLabel;

  @override
  State<CachedPhoto> createState() => _CachedPhotoState();
}

class _CachedPhotoState extends State<CachedPhoto> {
  Future<File>? _file;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _file ??= _load();
  }

  @override
  void didUpdateWidget(CachedPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _file = _load();
  }

  Future<File>? _load() {
    final PhotoCache cache;
    try {
      cache = context.read<PhotoCache>();
    } on ProviderNotFoundException {
      return null; // No cache above (isolated widget tests): network only.
    }
    return cache.get(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) {
      return Image.network(
        widget.url,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        semanticLabel: widget.semanticLabel,
        errorBuilder: (_, _, _) => widget.placeholder,
      );
    }
    return FutureBuilder<File>(
      future: file,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return widget.placeholder;
        return Image.file(
          data,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          semanticLabel: widget.semanticLabel,
          errorBuilder: (_, _, _) => widget.placeholder,
        );
      },
    );
  }
}
