import 'package:flutter/material.dart';
import '../../theme.dart';

class SearchBarWidget extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// نص الخانة وهو فاضية. الرئيسية بتسأل عن متجر أو منتج، وصفحة المتجر
  /// بتسأل عن صنف جوه المنيو.
  final String hintText;

  const SearchBarWidget({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hintText = 'ابحث عن متجر أو منتج...',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.page,
        AppSpace.x3,
        AppSpace.page,
        AppSpace.x2,
      ),
      child: SizedBox(
        height: 44,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: AppText.body,
          textAlignVertical: TextAlignVertical.center,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: AppText.bodyMuted,
            prefixIcon: const Icon(Icons.search, color: AppColors.primary, size: 20),
            prefixIconConstraints: const BoxConstraints(minWidth: 44),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  )
                : null,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }
}
