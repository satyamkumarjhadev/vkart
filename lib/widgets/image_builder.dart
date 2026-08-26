import 'package:cached_network_image/cached_network_image.dart';
import 'package:fade_shimmer/fade_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:sure_wholesaler/utils/image_url_utils.dart';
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
  final BoxFit fit;
  final double borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;

  const ImageBuilder({
    super.key,
    this.url,
    this.imageProvider,
    this.image,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 0,
    this.placeholder,
    this.errorWidget,
  });

  // ── helpers ────────────────────────────────────────────────────────────────

  String? get _resolvedUrl {
    final candidate =
        url ?? (image is NetworkImage ? (image as NetworkImage).url : null);
    return sanitizeImageUrl(candidate);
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
        fit: fit,
        // Adding a short fade-in for premium feel
        fadeInDuration: const Duration(milliseconds: 300),
        placeholder: (_, __) =>
            placeholder ??
            Container(
              width: width,
              height: height,
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
              child: Center(
                child: AppLoader(
                  size: 20,
                  strokeWidth: 2,
                  color: scheme.primary.withValues(alpha: 0.5),
                ),
              ),
            ),
        errorWidget: (_, __, ___) =>
            errorWidget ??
            Container(
              width: width,
              height: height,
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
              child: Center(
                child: Icon(
                  Icons.image_not_supported_outlined,
                  size: (width != null && width! < 50) ? 16.sp : 24.sp,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                ),
              ),
            ),
      );
    } else if (provider != null) {
      // ── asset / memory / other ───────────────────────────────────────────
      child = Image(
        image: provider,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return placeholder ??
              FadeShimmer(
                height: height!,
                width: width!,
                radius: 4,
                highlightColor: Color(0xffF9F9FB),
                baseColor: Color(0xffE6E8EB),
              );
        },
        errorBuilder: (_, __, ___) =>
            errorWidget ??
            Container(
              width: width,
              height: height,
              color: scheme.errorContainer,
              child: Icon(Icons.broken_image_outlined,
                  color: scheme.onErrorContainer),
            ),
      );
    } else {
      // ── fallback for no source ──────────────────────────────────────────
      child = errorWidget ??
          Container(
            width: width,
            height: height,
            color: scheme.surfaceContainerHighest,
            child: Icon(Icons.image_not_supported_outlined,
                color: scheme.onSurfaceVariant),
          );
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
