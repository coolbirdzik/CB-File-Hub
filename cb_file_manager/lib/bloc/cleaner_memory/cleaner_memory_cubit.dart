import 'package:flutter_bloc/flutter_bloc.dart';

import '../../services/memory/memory_analyzer.dart';
import '../../services/memory/memory_models.dart';

class CleanerMemoryState {
  final bool isLoading;

  /// The last snapshot; kept while a new one is read or after it failed.
  final MemoryReport? report;
  final String? errorMessage;

  const CleanerMemoryState({
    this.isLoading = false,
    this.report,
    this.errorMessage,
  });
}

class CleanerMemoryCubit extends Cubit<CleanerMemoryState> {
  final Future<MemoryReport> Function() _analyze;

  CleanerMemoryCubit({Future<MemoryReport> Function()? analyze})
    : _analyze = analyze ?? MemoryAnalyzer().analyze,
      super(const CleanerMemoryState());

  Future<void> refresh() async {
    if (state.isLoading) return;
    final previous = state.report;
    emit(CleanerMemoryState(isLoading: true, report: previous));
    CleanerMemoryState next;
    try {
      next = CleanerMemoryState(report: await _analyze());
    } catch (error) {
      next = CleanerMemoryState(report: previous, errorMessage: '$error');
    }
    if (!isClosed) emit(next);
  }
}
