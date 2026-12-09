import 'dart:async';

import 'package:flutter/material.dart';

import 'spotify_library.dart';
import 'studio_appearance.dart';

/// The segments of the library: «Tudo» and one per kind.
enum SpotifyLibrarySegment { all, artists, tracks, playlists, albums }

extension SpotifyLibrarySegmentLabel on SpotifyLibrarySegment {
  String get label => switch (this) {
    SpotifyLibrarySegment.all => 'Tudo',
    SpotifyLibrarySegment.artists => 'Artistas',
    SpotifyLibrarySegment.tracks => 'Músicas',
    SpotifyLibrarySegment.playlists => 'Playlists',
    SpotifyLibrarySegment.albums => 'Álbuns',
  };

  bool includes(SpotifyLibraryKind kind) => switch (this) {
    SpotifyLibrarySegment.all => true,
    SpotifyLibrarySegment.artists => kind == SpotifyLibraryKind.artist,
    SpotifyLibrarySegment.tracks =>
      kind == SpotifyLibraryKind.track || kind == SpotifyLibraryKind.episode,
    SpotifyLibrarySegment.playlists => kind == SpotifyLibraryKind.playlist,
    SpotifyLibrarySegment.albums => kind == SpotifyLibraryKind.album,
  };
}

String _kindLabel(SpotifyLibraryKind kind) => switch (kind) {
  SpotifyLibraryKind.artist => 'Artista',
  SpotifyLibraryKind.track => 'Música',
  SpotifyLibraryKind.album => 'Álbum',
  SpotifyLibraryKind.playlist => 'Playlist',
  SpotifyLibraryKind.show => 'Podcast',
  SpotifyLibraryKind.episode => 'Episódio',
};

/// A library's header, as Transpono's: its title and a one-line note.
/// Shared with the Spotify desktop library (spotify_desktop_library.dart).
class SpotifyLibraryHeader extends StatelessWidget {
  const SpotifyLibraryHeader({
    super.key,
    required this.title,
    required this.note,
  });

  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        // The Spotify app has no line under the title: only shown when
        // there is something to say (the library kept on this phone).
        if (note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: spotifySubdued, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

/// A library's chips, as Transpono's: «Tudo» and one per kind, in a
/// horizontal scroll. Shared with the Spotify desktop library.
class SpotifyLibraryChips extends StatelessWidget {
  const SpotifyLibraryChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final SpotifyLibrarySegment selected;
  final ValueChanged<SpotifyLibrarySegment> onSelected;

  @override
  Widget build(BuildContext context) {
    // As the Spotify app's (measured 09/12/2026): 32 high, from 16, 8 apart.
    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final SpotifyLibrarySegment segment
              in SpotifyLibrarySegment.values)
            _chip(segment),
        ],
      ),
    );
  }

  Widget _chip(SpotifyLibrarySegment segment) {
    final bool on = segment == selected;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: on ? spotifyGreen : const Color(0xFF2A2A2A),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => onSelected(segment),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: Text(
                segment.label,
                style: TextStyle(
                  color: on ? Colors.black : Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The row under the chips, as the Spotify app's (09/12/2026): «⇅ Recentes»
/// on the left (the order), the list/grid switch on the right. Without
/// [onSort] or [onGrid] that part only says how the list is (Spotify's own
/// list, in the desktop library, keeps Spotify's order).
class SpotifyLibrarySortRow extends StatelessWidget {
  const SpotifyLibrarySortRow({
    super.key,
    required this.label,
    this.onSort,
    this.grid = false,
    this.onGrid,
  });

  final String label;
  final VoidCallback? onSort;
  final bool grid;
  final VoidCallback? onGrid;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          const SizedBox(width: 6),
          InkWell(
            key: const Key('spotifyLibrarySort'),
            onTap: onSort,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.swap_vert, size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          if (onGrid != null)
            IconButton(
              key: const Key('spotifyLibraryGrid'),
              tooltip: grid ? 'Ver em lista' : 'Ver em grelha',
              onPressed: onGrid,
              icon: Icon(
                grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                size: 20,
                color: Colors.white,
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

/// Transpono's library for the Spotify source, in Spotify's own look: what
/// the user followed, hearted or saved in the Spotify page.
class SpotifyLibraryView extends StatefulWidget {
  const SpotifyLibraryView({
    super.key,
    required this.store,
    required this.onOpen,
  });

  final SpotifyLibraryStore store;
  final ValueChanged<SpotifyLibraryItem> onOpen;

  static const String emptyText =
      'Ainda não há nada na tua biblioteca. Toca em Seguir, ♡ ou Guardar no '
      'Spotify e aparece aqui.';
  static const String title = 'Sua Biblioteca';
  static const String localNote =
      'Guardada só neste telemóvel; não sincroniza com a conta Spotify.';

  @override
  State<SpotifyLibraryView> createState() => _SpotifyLibraryViewState();
}

class _SpotifyLibraryViewState extends State<SpotifyLibraryView> {
  SpotifyLibrarySegment _segment = SpotifyLibrarySegment.all;
  // «Recentes» (as saved) or «Alfabética», and list or grid, as the app.
  bool _alphabetical = false;
  bool _grid = false;

  // Swiped away: out of the list at once, before the store says so.
  final Set<String> _dismissed = <String>{};

  void _remove(String url) => widget.store.remove(url).ignore();

  @override
  Widget build(BuildContext context) {
    final double top = MediaQuery.paddingOf(context).top;
    return Material(
      key: const Key('spotifyLibrary'),
      color: spotifyBase,
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.white),
        child: AnimatedBuilder(
          animation: widget.store,
          builder: (BuildContext context, Widget? _) {
            // Gone from the store: a later save of it shows again.
            _dismissed.removeWhere((String url) => !widget.store.contains(url));
            final List<SpotifyLibraryItem> items = <SpotifyLibraryItem>[
              for (final SpotifyLibraryItem item in widget.store.items)
                if (_segment.includes(item.kind) &&
                    !_dismissed.contains(item.url))
                  item,
            ];
            if (_alphabetical) {
              items.sort(
                (SpotifyLibraryItem a, SpotifyLibraryItem b) =>
                    a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: top + 12),
                const SpotifyLibraryHeader(
                  title: SpotifyLibraryView.title,
                  note: SpotifyLibraryView.localNote,
                ),
                const SizedBox(height: 12),
                SpotifyLibraryChips(
                  selected: _segment,
                  onSelected: (SpotifyLibrarySegment segment) =>
                      setState(() => _segment = segment),
                ),
                const SizedBox(height: 8),
                SpotifyLibrarySortRow(
                  label: _alphabetical ? 'Alfabética' : 'Recentes',
                  onSort: () => setState(() => _alphabetical = !_alphabetical),
                  grid: _grid,
                  onGrid: () => setState(() => _grid = !_grid),
                ),
                Expanded(
                  child: items.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              SpotifyLibraryView.emptyText,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: spotifySubdued,
                                fontSize: 15,
                                height: 1.4,
                              ),
                            ),
                          ),
                        )
                      : _grid
                      ? GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 16,
                                crossAxisSpacing: 12,
                                childAspectRatio: 0.72,
                              ),
                          itemCount: items.length,
                          itemBuilder: (BuildContext context, int index) =>
                              _tile(items[index]),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 16),
                          itemCount: items.length,
                          itemBuilder: (BuildContext context, int index) =>
                              _row(items[index]),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _cover(SpotifyLibraryItem item, {double size = 64}) {
    final bool round = item.kind == SpotifyLibraryKind.artist;
    final IconData fallback = switch (item.kind) {
      SpotifyLibraryKind.artist => Icons.person,
      SpotifyLibraryKind.track => Icons.music_note,
      SpotifyLibraryKind.album => Icons.album,
      SpotifyLibraryKind.playlist => Icons.queue_music,
      SpotifyLibraryKind.show => Icons.podcasts,
      SpotifyLibraryKind.episode => Icons.podcasts,
    };
    final Widget placeholder = Container(
      color: const Color(0xFF282828),
      alignment: Alignment.center,
      child: Icon(fallback, color: spotifySubdued, size: 28),
    );
    final Widget image = item.image.isEmpty
        ? placeholder
        : Image.network(
            item.image,
            fit: BoxFit.cover,
            errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
                placeholder,
          );
    return SizedBox(
      width: size,
      height: size,
      child: round
          ? ClipOval(child: image)
          : ClipRRect(borderRadius: BorderRadius.circular(4), child: image),
    );
  }

  // A grid cell, as the app's grid: the cover filling the width, the name
  // under it and the kind in grey.
  Widget _tile(SpotifyLibraryItem item) {
    return InkWell(
      onTap: () => widget.onOpen(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) =>
                  _cover(item, size: box.maxWidth),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          Text(
            _kindLabel(item.kind),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: spotifySubdued, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _row(SpotifyLibraryItem item) {
    final String kind = _kindLabel(item.kind);
    final String subtitle = item.subtitle.isEmpty
        ? kind
        : '$kind • ${item.subtitle}';
    return Dismissible(
      key: ValueKey<String>('spotifyLibrary:${item.url}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: const Color(0xFFE22134),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: const Text(
          'Remover',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      onDismissed: (_) {
        setState(() => _dismissed.add(item.url));
        _remove(item.url);
      },
      child: InkWell(
        onTap: () => widget.onOpen(item),
        child: Padding(
          // The Spotify app's row: 80 high, a 64 cover, 12 to the text.
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          child: Row(
            children: [
              _cover(item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: spotifySubdued,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mais opções',
                icon: const Icon(Icons.more_horiz, color: spotifySubdued),
                color: const Color(0xFF282828),
                onSelected: (String choice) {
                  if (choice == 'remove') _remove(item.url);
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'remove',
                        child: Text(
                          'Remover',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
