import 'package:flutter/material.dart';

import '../../models/feature_catalog.dart';
import '../../widgets/state_views.dart';
import '../modules/module_screen.dart';
import '../../core/i18n/lang.dart';
import '../../widgets/motion.dart';

/// Searches app features. Searching the user's own records is added with feature 38.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final results = q.isEmpty
        ? <HealthFeature>[]
        : allFeatures
            .where((f) => isListedFeature(f) && f.title.toLowerCase().contains(q))
            .toList();

    return Scaffold(
      appBar: AppBar(
        // The search box grows open from the right when the screen opens.
        title: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.3, end: 1),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => Align(
            alignment: Alignment.centerRight,
            child: FractionallySizedBox(widthFactor: v, child: Opacity(opacity: v.clamp(0.0, 1.0), child: child)),
          ),
          child: TextField(
          autofocus: true,
          decoration: InputDecoration(
            hintText: tr('Search features, e.g. "medicine"'),
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        ),
      ),
      body: q.isEmpty
          ? EmptyView(
              icon: Icons.search,
              title: tr('Search the app'),
              message: tr('Type a word to find a health feature.'),
            )
          : results.isEmpty
              ? EmptyView(icon: Icons.search_off, title: tr('No results'), message: 'Nothing matches "$_query".')
              : ListView.separated(
                  key: ValueKey(q), // results glide in again for each new word
                  padding: const EdgeInsets.all(16),
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => FadeSlideIn(child: FeatureTile(feature: results[i])),
                ),
    );
  }
}
