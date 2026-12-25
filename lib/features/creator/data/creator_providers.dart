import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'creator_repository.dart';

// ---------------------------------------------------------------- creator side
final creatorProgrammeProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
    (ref) => ref.watch(creatorRepositoryProvider).programmeInfo());

final creatorDashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
    (ref) => ref.watch(creatorRepositoryProvider).dashboard());

final creatorAssignmentsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).myAssignments(limit: 100));

final creatorEarningsProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
    (ref) => ref.watch(creatorRepositoryProvider).myEarnings(limit: 24));

final creatorPerformanceProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).myPerformance());

final creatorContractsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).myContracts());

final creatorBundleProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>(
    (ref, id) => ref.watch(creatorRepositoryProvider).deliverableBundle(id));

// ------------------------------------------------------------------ admin side
final creatorIsAdminProvider =
    FutureProvider.autoDispose<bool>((ref) => ref.watch(creatorRepositoryProvider).isAdmin());

final creatorIsSuperProvider =
    FutureProvider.autoDispose<bool>((ref) => ref.watch(creatorRepositoryProvider).isSuper());

final creatorAdminOverviewProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
    (ref) => ref.watch(creatorRepositoryProvider).adminOverview());

/// Empty string means "all statuses".
final creatorAdminListProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>(
    (ref, status) => ref
        .watch(creatorRepositoryProvider)
        .adminList(status: status.isEmpty ? null : status, limit: 100));

final creatorAdminDetailProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>(
    (ref, id) => ref.watch(creatorRepositoryProvider).adminDetail(id));

final creatorReviewQueueProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).reviewQueue(limit: 60));

final creatorApplicationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).adminApplications());

final creatorAdminAssignmentsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).adminAssignments());

final creatorAssignmentDetailProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>(
    (ref, id) => ref.watch(creatorRepositoryProvider).assignmentDetail(id));

final creatorBonusesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).adminBonuses());

final creatorPendingAdjustmentsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).pendingAdjustments());

final creatorLevelsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).levels());

final creatorPayrollProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, DateTime>(
    (ref, month) => ref.watch(creatorRepositoryProvider).payrollSummary(month));

final creatorPaymentsQueueProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref.watch(creatorRepositoryProvider).paymentsQueue());

final creatorFundingProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, DateTime>(
    (ref, month) => ref.watch(creatorRepositoryProvider).fundingSummary(month));

final creatorAnalyticsProvider = FutureProvider.autoDispose<Map<String, dynamic>>(
    (ref) => ref.watch(creatorRepositoryProvider).analytics(months: 6));
