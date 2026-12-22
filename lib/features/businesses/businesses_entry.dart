// lib/features/businesses/businesses_entry.dart
// CONNECT Batch 8: ready-made entry points so shared files need only ONE line each.
// These open the Batch 8 screens with Navigator.push, so no router change is required.

import 'package:flutter/material.dart';

import 'businesses_admin.dart';
import 'businesses_core.dart';
import 'businesses_directory.dart';
import 'businesses_owner.dart';

/// Use from your own tile if you prefer: onTap: () => openBusinesses(context)
Future<void> openBusinesses(BuildContext context) => bizPush<void>(context, const BusinessesScreen());

/// Opens the owner dashboard directly.
Future<void> openMyBusinesses(BuildContext context) => bizPush<void>(context, const MyBusinessesScreen());

/// Opens the admin hub (Businesses & Ads).
Future<void> openBizAdmin(BuildContext context) => bizPush<void>(context, const BizAdminHub());

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Material(
          color: BizTheme.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BizTheme.radius),
            side: const BorderSide(color: BizTheme.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(BizTheme.radius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: BizTheme.surface, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: BizTheme.primary, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: BizTheme.h2),
                    const SizedBox(height: 2),
                    Text(subtitle, style: BizTheme.small),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: BizTheme.muted),
              ]),
            ),
          ),
        ),
      );
}

/// Drop into the Explore screen list.
class BusinessesExploreTile extends StatelessWidget {
  const BusinessesExploreTile({super.key});
  @override
  Widget build(BuildContext context) => _EntryCard(
        icon: Icons.storefront_outlined,
        title: 'CONNECT Businesses',
        subtitle: 'Shops & services on campus',
        onTap: () => openBusinesses(context),
      );
}

/// Drop into the admin dashboard list.
class BizAdminTile extends StatelessWidget {
  const BizAdminTile({super.key});
  @override
  Widget build(BuildContext context) => _EntryCard(
        icon: Icons.storefront_outlined,
        title: 'Businesses & Ads',
        subtitle: 'Approvals, verification, payments, campaigns',
        onTap: () => openBizAdmin(context),
      );
}
