import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Incremented whenever the active shop changes, is created, or session logs out
/// so shop-scoped listeners reload cleanly without circular dependencies.
final shopScopeEpochProvider = StateProvider<int>((ref) => 0);

/// Optional hook invoked after switching/creating shops or signing out to
/// invalidate module providers that hold cached state.
final shopInvalidatorCallbackProvider = Provider<void Function()>((ref) {
  return () {};
});
