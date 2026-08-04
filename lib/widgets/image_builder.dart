import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:sure_wholesaler/widgets/app_loader.dart';

/// Drop-in replacement for the old ImageBuilder.
///
/// Pass either [url] (network) or [imageProvider] (asset / memory).
/// If neither [width] nor [height] is given the widget expands to fill its
/// parent — the parent must therefore be bounded in both axes.
class ImageBuilder extends StatelessWidget {
  /// Network URL.  Takes priority over [imageProvider].
  final String? url;

  /// Any non-network ImageProvider (AssetImage, MemoryImage, …).
  final ImageProvider? imageProvider;

  /// For backwards-compatibility: an arbitrary ImageProvider.
  /// If it is a NetworkImage the URL is extracted automatically.
  final ImageProvider? image;

  final double? width;
  final double? height;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final BoxFit fit;
  final double borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;
  final FilterQuality filterQuality; // New field

  const ImageBuilder({
    super.key,
    this.url,
    this.imageProvider,
    this.image,
    this.width,
    this.height,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    this.placeholder,
    this.errorWidget,
    this.filterQuality = FilterQuality.low, // Default to low for performance
  }) : assert(
          url != null || imageProvider != null || image != null,
          'Provide url, imageProvider, or image.',
        );

  // ── helpers ────────────────────────────────────────────────────────────────

  String? get _resolvedUrl {
    if (url != null) return url;
    final src = image;
    if (src is NetworkImage) return src.url;
    return null;
  }

  ImageProvider? get _resolvedProvider {
    if (imageProvider != null) return imageProvider;
    final src = image;
    if (src != null && src is! NetworkImage) return src;
    return null;
  }

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final networkUrl = _resolvedUrl;
    final provider = _resolvedProvider;

    Widget child;

    if (networkUrl != null) {
      // ── network ─────────────────────────────────────────────────────────
      child = CachedNetworkImage(
        imageUrl: networkUrl,
        width: width,
        height: height,
        memCacheWidth: memCacheWidth,
        memCacheHeight: memCacheHeight,
        fit: fit,
        filterQuality: filterQuality,
        placeholder: (_, __) =>
            placeholder ??
            Container(
              width: width,
              height: height,
              color: scheme.surfaceContainerHighest,
              child: Center(
                child: AppLoader(
                  strokeWidth: 2,
                  color: scheme.primary,
                ),
              ),
            ),
        errorWidget: (_, __, ___) =>
            errorWidget ??
            Container(
              width: width,
              height: height,
              color: scheme.errorContainer,
              child: Icon(Icons.broken_image_outlined, color: scheme.onErrorContainer),
            ),
      );
    } else if (provider != null) {
      // ── asset / memory / other ───────────────────────────────────────────
      child = Image(
        image: provider,
        width: width,
        height: height,
        fit: fit,
        filterQuality: filterQuality,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return placeholder ??
              Container(
                width: width,
                height: height,
                color: scheme.surfaceContainerHighest,
                child: const Center(
                  child: AppLoader(strokeWidth: 2),
                ),
              );
        },
        errorBuilder: (_, __, ___) =>
            errorWidget ??
            Container(
              width: width,
              height: height,
              color: scheme.errorContainer,
              child: Icon(Icons.broken_image_outlined, color: scheme.onErrorContainer),
            ),
      );
    } else {
      child = const SizedBox.shrink();
    }

    // When no explicit dimensions are given, expand to fill the bounded parent.
    if (width == null && height == null) {
      child = SizedBox.expand(child: child);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }
}
