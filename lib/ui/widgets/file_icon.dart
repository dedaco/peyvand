import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Icon + color for a file based on its extension. Used everywhere files are
/// listed (sending queue, transfer tasks, received list, share sheet).
class FileTypeIcon extends StatelessWidget {
  const FileTypeIcon({super.key, required this.name, this.size = 34});
  final String name;
  final double size;

  static const Color _purple = Color(0xFFA78BFA);
  static const Color _green = Color(0xFF66BB6A);
  static const Color _amber = Color(0xFFFFB74D);
  static const Color _teal = Color(0xFF4DD0C1);
  static const Color _red = Color(0xFFE57373);

  /// (icon, color) for the given file name.
  static (IconData, Color) dataFor(String name) {
    final lower = name.toLowerCase();
    final m = RegExp(r'\.([a-z0-9]+)$').firstMatch(lower)?.group(1) ?? '';
    const images = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic', 'svg', 'ico'};
    const videos = {'mp4', 'mkv', 'avi', 'mov', 'webm', 'wmv', 'flv', '3gp', 'm4v'};
    const audios = {'mp3', 'wav', 'ogg', 'm4a', 'flac', 'aac', 'opus', 'wma'};
    const docs = {'doc', 'docx', 'rtf', 'odt', 'txt', 'md', 'pages'};
    const sheets = {'xls', 'xlsx', 'csv', 'ods', 'numbers'};
    const slides = {'ppt', 'pptx', 'odp', 'key'};
    const archives = {'zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz'};
    const codes = {'py', 'js', 'ts', 'dart', 'java', 'kt', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'php', 'rb', 'swift', 'html', 'css', 'json', 'xml', 'yml', 'yaml', 'sh'};
    const installers = {'exe', 'msi', 'dmg', 'bat', 'ps1', 'cmd', 'deb', 'rpm'};

    if (images.contains(m)) return (Icons.image_rounded, P.blue);
    if (videos.contains(m)) return (Icons.movie_rounded, _purple);
    if (audios.contains(m)) return (Icons.music_note_rounded, _green);
    if (m == 'pdf') return (Icons.picture_as_pdf_rounded, _red);
    if (docs.contains(m)) return (Icons.description_rounded, P.blue);
    if (sheets.contains(m)) return (Icons.table_chart_rounded, _green);
    if (slides.contains(m)) return (Icons.slideshow_rounded, _amber);
    if (archives.contains(m)) return (Icons.folder_zip_rounded, _amber);
    if (m == 'apk') return (Icons.android_rounded, _green);
    if (installers.contains(m)) return (Icons.terminal_rounded, _teal);
    if (codes.contains(m)) return (Icons.code_rounded, _teal);
    return (Icons.insert_drive_file_rounded, P.blue);
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = dataFor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(icon, size: size * .55, color: color),
    );
  }
}
