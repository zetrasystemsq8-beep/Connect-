import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/academics/data/academics_models.dart';
import '../../features/academics/presentation/academics_screen.dart';
import '../../features/academics/presentation/assignments_screen.dart';
import '../../features/academics/presentation/cgpa_screen.dart';
import '../../features/academics/presentation/courses_screen.dart';
import '../../features/academics/presentation/library_screen.dart';
import '../../features/academics/presentation/timetable_screen.dart';
import '../../features/academics/presentation/upload_screen.dart';
import '../../features/auth/data/auth_repository.dart';
import '../../features/creator/creator_routes.dart';
import '../../features/admin/admin_screens.dart';
import '../../features/campus_star/star_admin.dart';
import '../../features/campus_star/star_hub.dart';
import '../../features/campus_star/verification_screens.dart';
import '../../features/admin/admin_platform.dart';
import '../../features/admin/app_version_admin.dart';
import '../../features/updates/update_gate.dart';
import '../../features/announcements/announcements.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/community/presentation/community_screen.dart';
import '../../features/community/presentation/composer_screen.dart';
import '../../features/community/presentation/feed_screen.dart';
import '../../features/community/presentation/moderation_screen.dart';
import '../../features/community/presentation/post_detail_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/elections/committee_screens.dart';
import '../../features/elections/election_actions_screens.dart';
import '../../features/elections/election_manage_screen.dart';
import '../../features/elections/elections_models.dart';
import '../../features/elections/elections_screens.dart';
import '../../features/elections/representatives_screen.dart';
import '../../features/clubs/clubs.dart';
import '../../features/events/events_data.dart';
import '../../features/events/events_screens.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/lostfound/lost_found.dart';
import '../../features/marketplace/listing_detail_screen.dart';
import '../../features/marketplace/listing_form_screen.dart';
import '../../features/marketplace/marketplace_data.dart';
import '../../features/marketplace/marketplace_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/messages_screen.dart';
import '../../features/messaging/presentation/new_chat_screen.dart';
import '../../features/notifications/notifications.dart';
import '../../features/opportunities/opportunities.dart';
import '../../features/services/services.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/settings/settings.dart';
import '../../features/shell/main_shell.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final refresh = GoRouterRefreshStream(auth.authChanges);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loggedIn = auth.currentSession != null;
      final loc = state.matchedLocation;
      const publicRoutes = {'/welcome', '/login', '/register', '/forgot'};
      if (!loggedIn && !publicRoutes.contains(loc)) return '/welcome';
      // /register is excluded so the success screen can finish showing.
      if (loggedIn && (loc == '/welcome' || loc == '/login')) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
      GoRoute(path: '/forgot', builder: (_, __) => const ForgotPasswordScreen()),
      GoRoute(path: '/update', builder: (_, __) => const UpdateRouteScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, s) => ChatScreen(conversationId: s.pathParameters['id']!),
      ),
      ...creatorRoutes,
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          // ---- Home ----
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => const HomeScreen(),
              routes: [
                GoRoute(
                  path: 'messages',
                  builder: (_, __) => const MessagesScreen(),
                  routes: [
                    GoRoute(path: 'new', builder: (_, __) => const NewChatScreen()),
                    GoRoute(path: 'group', builder: (_, __) => const NewGroupScreen()),
                  ],
                ),
                GoRoute(
                  path: 'notifications',
                  builder: (_, __) => const NotificationsScreen(),
                ),
                GoRoute(
                  path: 'announcements',
                  builder: (_, __) => const AnnouncementsScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) => AnnouncementFormScreen(item: s.extra as Announcement?),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          // ---- Academics ----
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/academics',
              builder: (_, __) => const AcademicsScreen(),
              routes: [
                GoRoute(
                  path: 'courses',
                  builder: (_, __) => const CoursesScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) =>
                          CourseFormScreen(course: s.extra as Course?),
                    ),
                  ],
                ),
                GoRoute(path: 'cgpa', builder: (_, __) => const CgpaScreen()),
                GoRoute(
                  path: 'timetable',
                  builder: (_, __) => const TimetableScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) {
                        final x = s.extra;
                        return TimetableFormScreen(
                          entry: x is TimetableEntry ? x : null,
                          initialDay: x is int ? x : null,
                        );
                      },
                    ),
                  ],
                ),
                GoRoute(
                  path: 'assignments',
                  builder: (_, __) => const AssignmentsScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) =>
                          AssignmentFormScreen(assignment: s.extra as Assignment?),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'library/:section',
                  builder: (_, s) =>
                      LibraryScreen(section: s.pathParameters['section']!),
                ),
                GoRoute(
                  path: 'upload',
                  builder: (_, s) => UploadScreen(initialKind: s.extra as String?),
                ),
              ],
            ),
          ]),
          // ---- Community ----
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/community',
              builder: (_, __) => const CommunityScreen(),
              routes: [
                GoRoute(
                  path: 'c/:id',
                  builder: (_, s) =>
                      FeedScreen(communityId: s.pathParameters['id']!),
                  routes: [
                    GoRoute(
                      path: 'new',
                      builder: (_, s) =>
                          ComposerScreen(communityId: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'post/:id',
                  builder: (_, s) =>
                      PostDetailScreen(postId: s.pathParameters['id']!),
                ),
              ],
            ),
          ]),
          // ---- Explore ----
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/explore',
              builder: (_, __) => const ExploreScreen(),
              routes: [
                GoRoute(
                  path: 'marketplace',
                  builder: (_, __) => const MarketplaceScreen(),
                  routes: [
                    GoRoute(
                      path: 'new',
                      builder: (_, s) => ListingFormScreen(
                          initialCategory: s.extra is String ? s.extra as String : null),
                    ),
                    GoRoute(
                      path: 'edit',
                      builder: (_, s) => ListingFormScreen(listing: s.extra as Listing?),
                    ),
                    GoRoute(
                      path: 'item/:id',
                      builder: (_, s) =>
                          ListingDetailScreen(listingId: s.pathParameters['id']!),
                    ),
                    GoRoute(
                      path: 'seller/:id',
                      builder: (_, s) => SellerScreen(userId: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'accommodation',
                  builder: (_, __) => const MarketplaceScreen(
                    title: 'Accommodation',
                    lockedCategory: 'accommodation',
                  ),
                ),
                GoRoute(
                  path: 'events',
                  builder: (_, __) => const EventsScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) => EventFormScreen(event: s.extra as CampusEvent?),
                    ),
                    GoRoute(
                      path: 'item/:id',
                      builder: (_, s) =>
                          EventDetailScreen(eventId: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'opportunities',
                  builder: (_, __) => const OpportunitiesScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) =>
                          OpportunityFormScreen(item: s.extra as Opportunity?),
                    ),
                    GoRoute(
                      path: 'item/:id',
                      builder: (_, s) => OpportunityDetailScreen(
                          opportunityId: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'elections',
                  builder: (_, __) => const ElectionsScreen(),
                  routes: [
                    GoRoute(
                      path: 'e/:id',
                      builder: (_, s) =>
                          ElectionDetailScreen(electionId: s.pathParameters['id']!),
                      routes: [
                        GoRoute(
                          path: 'apply',
                          builder: (_, s) => ApplyScreen(electionId: s.pathParameters['id']!),
                        ),
                        GoRoute(
                          path: 'vote',
                          builder: (_, s) => VoteScreen(electionId: s.pathParameters['id']!),
                        ),
                        GoRoute(
                          path: 'complaint',
                          builder: (_, s) =>
                              ComplaintFormScreen(electionId: s.pathParameters['id']!),
                        ),
                      ],
                    ),
                    GoRoute(
                      path: 'committee',
                      builder: (_, __) => const CommitteeScreen(),
                      routes: [
                        GoRoute(
                          path: 'new',
                          builder: (_, s) => ElectionFormScreen(committee: s.extra as Committee?),
                        ),
                        GoRoute(
                          path: 'edit',
                          builder: (_, s) => ElectionFormScreen(election: s.extra as Election?),
                        ),
                        GoRoute(
                          path: 'manage/:id',
                          builder: (_, s) =>
                              ElectionManageScreen(electionId: s.pathParameters['id']!),
                        ),
                      ],
                    ),
                    GoRoute(
                      path: 'committees',
                      builder: (_, __) => const CommitteesAdminScreen(),
                      routes: [
                        GoRoute(
                          path: ':id',
                          builder: (_, s) =>
                              CommitteeMembersScreen(committee: s.extra as Committee),
                        ),
                      ],
                    ),
                  ],
                ),
                GoRoute(
                  path: 'lost-found',
                  builder: (_, __) => const LostFoundScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) => LostFoundFormScreen(item: s.extra as LostFoundItem?),
                    ),
                    GoRoute(
                      path: 'item/:id',
                      builder: (_, s) => LostFoundDetailScreen(itemId: s.pathParameters['id']!),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'clubs',
                  builder: (_, __) => const ClubsScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) => ClubFormScreen(club: s.extra as Club?),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'campus-star',
                  builder: (_, __) => const StarHubScreen(),
                  routes: [
                    GoRoute(path: 'apply', builder: (_, __) => const StarApplyScreen()),
                  ],
                ),
                GoRoute(
                  path: 'hall',
                  builder: (_, __) => const HallListScreen(),
                  routes: [
                    GoRoute(path: ':id', builder: (_, s) => HallDetailScreen(id: s.pathParameters['id']!)),
                  ],
                ),
                GoRoute(
                  path: 'governance',
                  builder: (_, __) => const RepresentativesScreen(),
                  routes: [
                    GoRoute(
                      path: 'rep/:id',
                      builder: (_, s) =>
                          RepresentativeDetailScreen(rep: s.extra as Representative),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'services',
                  builder: (_, __) => const ServicesScreen(),
                  routes: [
                    GoRoute(
                      path: 'form',
                      builder: (_, s) =>
                          ServiceFormScreen(item: s.extra as CampusService?),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          // ---- Profile ----
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/profile',
              builder: (_, __) => const ProfileScreen(),
              routes: [
                GoRoute(
                  path: 'edit',
                  builder: (_, __) => const EditProfileScreen(),
                ),
                GoRoute(
                  path: 'verification',
                  builder: (_, __) => const VerificationScreen(),
                ),
                GoRoute(
                  path: 'moderation',
                  builder: (_, __) => const ModerationScreen(),
                ),
                GoRoute(
                  path: 'settings',
                  builder: (_, __) => const SettingsScreen(),
                ),
                GoRoute(
                  path: 'admin',
                  builder: (_, __) => const AdminDashboardScreen(),
                  routes: [
                    GoRoute(path: 'students', builder: (_, __) => const AdminStudentsScreen()),
                    GoRoute(path: 'lists', builder: (_, __) => const AdminListsScreen()),
                    GoRoute(path: 'log', builder: (_, __) => const AdminLogScreen()),
                    GoRoute(path: 'app', builder: (_, __) => const AppVersionAdminScreen()),
                    GoRoute(path: 'analytics', builder: (_, __) => const AnalyticsScreen()),
                    GoRoute(path: 'campaigns', builder: (_, __) => const CampaignsScreen()),
                    GoRoute(path: 'settings', builder: (_, __) => const PlatformSettingsScreen()),
                    GoRoute(
                      path: 'campus-star',
                      builder: (_, __) => const StarAdminScreen(),
                      routes: [
                        GoRoute(path: 'form', builder: (_, s) => StarCycleFormScreen(existing: s.extra as Map<String, dynamic>?)),
                        GoRoute(path: 'cycle/:id', builder: (_, s) => StarCycleAdminScreen(cycleId: s.pathParameters['id']!)),
                        GoRoute(path: 'winner/:id', builder: (_, s) => WinnerPrepScreen(cycleId: s.pathParameters['id']!)),
                        GoRoute(path: 'audit', builder: (_, s) => StarAuditScreen(cycleId: s.uri.queryParameters['cycle'])),
                      ],
                    ),
                    GoRoute(path: 'verifications', builder: (_, __) => const VerificationQueueScreen()),
                    GoRoute(path: 'privacy', builder: (_, __) => const PrivacyQueueScreen()),
                  ],
                ),
              ],
            ),
          ]),
        ],
      ),
    ],
  );
});
