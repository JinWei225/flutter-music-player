import 'album.dart';
import 'track.dart';

/// An artist as the library groups them: by album artist, so a guest spot
/// stays with the album it belongs to rather than becoming an artist of its
/// own.
class Artist {
  final String name;

  /// Their albums, in the library's album order.
  final List<Album> albums;

  const Artist({required this.name, required this.albums});

  /// Every song on their albums, album by album in running order.
  List<Track> get tracks => [for (final a in albums) ...a.tracks];

  int get songCount => albums.fold(0, (n, a) => n + a.tracks.length);

  Duration get totalDuration =>
      albums.fold(Duration.zero, (sum, a) => sum + a.totalDuration);

  /// The albums' artists, alphabetically, ignoring case.
  static List<Artist> group(List<Album> albums) {
    final byName = <String, List<Album>>{};
    for (final a in albums) {
      byName.putIfAbsent(a.artist, () => <Album>[]).add(a);
    }
    final artists = [
      for (final e in byName.entries) Artist(name: e.key, albums: e.value),
    ];
    artists.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return artists;
  }
}
