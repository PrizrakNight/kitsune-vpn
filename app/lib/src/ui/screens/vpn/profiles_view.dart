import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/vpn_profile.dart';
import '../../../state/vpn_store.dart';
import '../../../theme/kitsune_theme.dart';
import '../../../theme/palette.dart';
import '../../vpn_format.dart';
import '../../widgets/common.dart';
import '../../widgets/diagnostics.dart';
import '../../widgets/vpn_widgets.dart';
import 'import_screen.dart';
import 'profile_screen.dart';

enum _ListAction { measureTcp, sort, removeDuplicates, removeUnreachable }

/// List of VPN profiles: the choice of the primary one, the Swap pool and subscriptions.
class ProfilesView extends StatefulWidget {
  const ProfilesView({super.key, this.header});

  final Widget? header;

  @override
  State<ProfilesView> createState() => _ProfilesViewState();
}

class _ProfilesViewState extends State<ProfilesView> {
  /// The search field appears once the list gets longer than this.
  static const int _searchFrom = 12;

  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final query = _query.toLowerCase();
    final visible = [
      for (final profile in store.profiles)
        if (query.isEmpty || '${profile.name} ${profile.address} ${profile.summary}'.toLowerCase().contains(query))
          profile,
    ];
    final groups = <(Subscription?, List<VpnProfile>)>[
      (
        null,
        [
          for (final p in visible)
            if (p.subscriptionId == null) p,
        ],
      ),
      for (final subscription in store.subscriptions)
        (
          subscription,
          [
            for (final p in visible)
              if (p.subscriptionId == subscription.id) p,
          ],
        ),
    ];
    final pool = store.profiles.where((p) => p.inSwap && !p.isCustom).length;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverList.list(
            children: [
              ?widget.header,
              _SwapCard(enabled: store.settings.swap, onChanged: (on) => store.change({'swap': on})),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: SectionLabel(s.vpn.poolCount(pool, store.profiles.length))),
                  IconButton(
                    tooltip: s.vpn.measure,
                    onPressed: store.profiles.isEmpty ? null : () => unawaited(_measure(store)),
                    icon: const Icon(Icons.speed, color: Palette.link),
                  ),
                  PopupMenuButton<_ListAction>(
                    enabled: store.profiles.isNotEmpty,
                    color: Palette.plum,
                    iconColor: Palette.textSecondary,
                    onSelected: (action) => unawaited(_run(store, action)),
                    itemBuilder: (context) => [
                      PopupMenuItem(value: _ListAction.measureTcp, child: Text(s.vpn.measureTcp)),
                      PopupMenuItem(value: _ListAction.sort, child: Text(s.vpn.sortByLatency)),
                      PopupMenuItem(value: _ListAction.removeDuplicates, child: Text(s.vpn.removeDuplicates)),
                      PopupMenuItem(value: _ListAction.removeUnreachable, child: Text(s.vpn.removeUnreachable)),
                    ],
                  ),
                ],
              ),
              if (store.profiles.length > _searchFrom) ...[
                TextField(
                  onChanged: (text) => setState(() => _query = text),
                  decoration: InputDecoration(hintText: s.vpn.search, prefixIcon: const Icon(Icons.search)),
                ),
                const SizedBox(height: 10),
              ],
              if (store.profiles.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(s.vpn.noProfilesText, textAlign: TextAlign.center, style: TextStyles.body),
                ),
            ],
          ),
        ),
        for (final (subscription, profiles) in groups) ...[
          if (subscription != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              sliver: SliverToBoxAdapter(
                child: _SubscriptionHeader(subscription: subscription, count: profiles.length),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.builder(
              itemCount: profiles.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProfileRow(profile: profiles[index]),
              ),
            ),
          ),
        ],
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
          sliver: SliverList.list(
            children: [
              if (store.profiles.isNotEmpty) ...[
                Text(s.vpn.listHint, style: TextStyles.caption),
                const SizedBox(height: 14),
              ],
              OutlinedButton.icon(
                onPressed: () => openScreen(context, const ImportScreen()),
                icon: const Icon(Icons.add),
                label: Text(s.vpn.addConfig),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _measure(VpnStore store, {bool tcp = false}) async {
    try {
      await store.measure(tcp: tcp);
    } on Exception catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _run(VpnStore store, _ListAction action) async {
    final s = AppStrings.of(context);
    switch (action) {
      case _ListAction.measureTcp:
        await _measure(store, tcp: true);
      case _ListAction.sort:
        store.sortByLatency();
      case _ListAction.removeDuplicates:
        showMessage(context, s.vpn.removed(store.removeDuplicates()));
      case _ListAction.removeUnreachable:
        if (await confirm(context, title: s.vpn.removeUnreachable, action: s.delete) && mounted) {
          showMessage(context, s.vpn.removed(store.removeUnreachable()));
        }
    }
  }
}

class _SwapCard extends StatelessWidget {
  const _SwapCard({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Material(
      color: enabled ? Palette.infoSurface : Palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: enabled ? Palette.accent : Palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: SwitchRow(
        title: 'Swap',
        subtitle: enabled ? s.vpn.swapOn : s.vpn.swapOff,
        value: enabled,
        onChanged: onChanged,
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.profile});

  final VpnProfile profile;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final store = VpnScope.of(context);
    final isPrimary = profile.id == store.primary?.id;
    final isActive = store.status.isOn && profile.id == store.active?.id;
    final swap = store.settings.swap;
    final note = [
      if (isPrimary) s.vpn.primary,
      if (isActive) phaseText(s, store.status.phase).toLowerCase(),
      if (!isPrimary && !isActive && swap && profile.inSwap && !profile.isCustom) s.vpn.standby,
      profile.summary,
    ].join(' · ');
    return Material(
      color: isPrimary ? Palette.infoSurface : Palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: isPrimary ? Palette.accent : Palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => store.setPrimary(profile.id),
        onLongPress: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 0, 6),
          child: Row(
            children: [
              Semantics(
                label: s.vpn.inSwap(profile.name),
                child: Checkbox(
                  value: profile.inSwap && !profile.isCustom,
                  activeColor: Palette.accent,
                  side: const BorderSide(color: Palette.textFaint, width: 1.5),
                  onChanged: swap && !profile.isCustom ? (on) => store.setInSwap(profile.id, on!) : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.caption.copyWith(color: isActive ? Palette.successText : null),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              LatencyLabel(
                latency: store.status.latency[profile.id] ?? profile.latency,
                isMeasuring: store.measuring.contains(profile.id),
              ),
              IconButton(
                tooltip: s.details,
                onPressed: () => _open(context),
                icon: const Icon(Icons.more_vert, size: 20, color: Palette.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) => openScreen(context, ProfileScreen(profileId: profile.id));
}

enum _SubscriptionAction { rename, interval, delete }

class _SubscriptionHeader extends StatefulWidget {
  const _SubscriptionHeader({required this.subscription, required this.count});

  final Subscription subscription;
  final int count;

  @override
  State<_SubscriptionHeader> createState() => _SubscriptionHeaderState();
}

class _SubscriptionHeaderState extends State<_SubscriptionHeader> {
  bool _loading = false;

  Subscription get _subscription => widget.subscription;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final expires = _subscription.expires;
    final info = [
      s.vpn.profileCount(widget.count),
      if (_subscription.total > 0)
        '${formatBytes(s, _subscription.used)} / ${formatBytes(s, _subscription.total)}'
      else if (_subscription.used > 0)
        formatBytes(s, _subscription.used),
      if (expires != null) s.vpn.until(MaterialLocalizations.of(context).formatShortDate(expires)),
    ].join(' · ');
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_subscription.name, overflow: TextOverflow.ellipsis, style: TextStyles.cardTitle),
              Text(info, style: TextStyles.caption),
            ],
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else
          IconButton(
            tooltip: s.vpn.refresh,
            onPressed: () => unawaited(_refresh()),
            icon: const Icon(Icons.refresh, color: Palette.link),
          ),
        PopupMenuButton<_SubscriptionAction>(
          color: Palette.plum,
          iconColor: Palette.textSecondary,
          onSelected: (action) => unawaited(_run(action)),
          itemBuilder: (context) => [
            PopupMenuItem(value: _SubscriptionAction.rename, child: Text(s.vpn.rename)),
            PopupMenuItem(
              value: _SubscriptionAction.interval,
              child: Text(s.vpn.autoUpdate(_subscription.intervalHours)),
            ),
            PopupMenuItem(value: _SubscriptionAction.delete, child: Text(s.delete)),
          ],
        ),
      ],
    );
  }

  Future<void> _refresh() async {
    final s = AppStrings.of(context);
    setState(() => _loading = true);
    try {
      final count = await VpnScope.read(context).refreshSubscription(_subscription.id);
      if (mounted) showMessage(context, s.vpn.updated(count));
    } on Exception catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(_SubscriptionAction action) async {
    final s = AppStrings.of(context);
    final store = VpnScope.read(context);
    switch (action) {
      case _SubscriptionAction.rename:
        final name = await askText(context, title: s.vpn.rename, initial: _subscription.name);
        if (name != null && name.isNotEmpty) store.updateSubscription(_subscription.copyWith(name: name));
      case _SubscriptionAction.interval:
        store.updateSubscription(_subscription.copyWith(intervalHours: _subscription.intervalHours == 0 ? 24 : 0));
      case _SubscriptionAction.delete:
        if (await confirm(context, title: s.vpn.deleteQuestion(_subscription.name), action: s.delete)) {
          store.removeSubscription(_subscription.id);
        }
    }
  }
}
