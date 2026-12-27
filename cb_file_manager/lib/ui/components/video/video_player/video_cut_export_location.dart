import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../config/translation_helper.dart';
import '../../../../design_system/cb_design_system.dart';

class VideoCutFolderField extends StatelessWidget {
  const VideoCutFolderField({
    super.key,
    required this.folder,
    required this.onChoose,
    required this.onReset,
  });

  final String folder;
  final VoidCallback? onChoose;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final tr = context.tr;
    final colors = context.cb.colors;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Tooltip(
              message: folder,
              child: Container(
                height: constraints.maxWidth >= 460 ? 36 : 30,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: colors.surfaceSunken,
                  borderRadius: BorderRadius.circular(CbRadii.md),
                ),
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsLight.folder,
                      size: 16,
                      color: colors.icon,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        folder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CbTypography.body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (onReset != null)
            CbButton.icon(
              icon: PhosphorIconsLight.arrowCounterClockwise,
              tooltip: tr.cutInPlace,
              size: CbButtonSize.sm,
              onPressed: onReset,
            ),
          if (constraints.maxWidth >= 460)
            CbButton(
              label: tr.cutChooseOtherFolder,
              icon: PhosphorIconsLight.folderOpen,
              onPressed: onChoose,
            )
          else
            CbButton.icon(
              icon: PhosphorIconsLight.folderOpen,
              tooltip: tr.cutChooseOtherFolder,
              size: CbButtonSize.sm,
              onPressed: onChoose,
            ),
        ],
      ),
    );
  }
}
