import 'package:go_router/go_router.dart';

import 'presentation/admin_hub_screen.dart';
import 'presentation/admin_insights_screen.dart';
import 'presentation/admin_money_screens.dart';
import 'presentation/admin_people_screens.dart';
import 'presentation/admin_work_screens.dart';
import 'presentation/creator_contract_screens.dart';
import 'presentation/creator_hub_screen.dart';
import 'presentation/creator_work_screens.dart';

/// Add to the top level of the app router (outside the bottom-navigation shell):
///   routes: [ ..., ...creatorRoutes, ... ]
/// Every route sits behind the router's existing login redirect.
final List<RouteBase> creatorRoutes = [
  GoRoute(
    path: '/creator',
    builder: (_, __) => const CreatorHubScreen(),
    routes: [
      GoRoute(path: 'work/:id', builder: (_, s) => CreatorDeliverableScreen(id: s.pathParameters['id']!)),
      GoRoute(path: 'editor/:id', builder: (_, s) => CreatorEditorScreen(id: s.pathParameters['id']!)),
      GoRoute(path: 'contract/:id', builder: (_, s) => CreatorContractScreen(id: s.pathParameters['id']!)),
    ],
  ),
  GoRoute(
    path: '/creator-admin',
    builder: (_, __) => const CreatorAdminHubScreen(),
    routes: [
      GoRoute(path: 'people/:id', builder: (_, s) => AdminCreatorDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(
        path: 'review/:id',
        builder: (_, s) {
          final Map extra = s.extra is Map ? s.extra as Map : const {};
          return AdminReviewScreen(
            id: s.pathParameters['id']!,
            role: extra['my_role']?.toString() ?? 'admin',
            creatorName: extra['creator']?.toString(),
          );
        },
      ),
      GoRoute(path: 'offer/:id', builder: (_, s) => AdminOfferContractScreen(creatorId: s.pathParameters['id']!)),
      GoRoute(path: 'assess/:id', builder: (_, s) => AdminAssessmentScreen(creatorId: s.pathParameters['id']!)),
      GoRoute(path: 'invite', builder: (_, __) => const AdminInviteScreen()),
      GoRoute(path: 'applications', builder: (_, __) => const AdminApplicationsScreen()),
      GoRoute(path: 'assignment/new', builder: (_, __) => const AdminAssignmentFormScreen()),
      GoRoute(path: 'assignment/:id', builder: (_, s) => AdminAssignmentDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: 'payroll', builder: (_, __) => const AdminPayrollScreen()),
      GoRoute(path: 'payments', builder: (_, __) => const AdminPaymentsScreen()),
      GoRoute(path: 'funding', builder: (_, __) => const AdminFundingScreen()),
      GoRoute(path: 'bonuses', builder: (_, __) => const AdminBonusesScreen()),
      GoRoute(path: 'levels', builder: (_, __) => const AdminLevelsScreen()),
      GoRoute(path: 'analytics', builder: (_, __) => const AdminAnalyticsScreen()),
    ],
  ),
];
