---
description: Layer 7 of the app stack - the my-songs screen for artists and managers, with cursor pagination, the summary header, a full queue and explicit empty, error and denied states, against the contract in web main 88e0cf300.
---

# Layer 7 — My songs (`feat/my-songs`)

`feat/my-songs` gives an artist or manager a screen with the songs they own. The server already
exposes the three routes; the app adds the entry, the cursor-paginated list, the summary header and
the queue actions without deriving ownership on the client.

**Commit:** `feat: let artists reach their own songs`
**Anchor:** `feat/my-songs`
**Parent:** `feat/roles-visibility`

## 1. Need

The Library offered “Songs”, “Favorites” and the rest of the catalogue, but there was no place for a
creator to find their own uploads. Filtering the general song list on the client would be wrong: it
would page through the whole catalogue while pretending to know ownership, and it would disagree with
the server about visibility and role. The backend already has `/api/my-songs`, its summary and its
queue, so this layer consumes them and adds no endpoint.

Out of scope: upload, editing, deleting, bulk visibility changes and moderation. Those stay in the web
client or in their own layers. The layer adds no `web` change and no backend item.

## 2. Contract

All three routes require authentication and are scoped to the caller. Anonymous sessions receive
empty lists; the app still hides the screen because an anonymous account never holds `manage songs`.

### 2.1 List

```text
GET /api/my-songs?cursor=&sort=title&order=asc
```

| Item | Value |
|---|---|
| Page size | `50` songs. |
| Pagination | Cursor. `cursor` is used **only when the key is present**, even with an empty value. |
| First page | The app always sends `cursor=`; without the key the server would fall back to `simplePaginate` and `?page=`. |
| Next page | `cursor=<meta.next_cursor>`, URL-encoded before it enters the query string. |
| Sort | `sort=title` for both routes; the server normalizes the alias to `songs.title_sort`. |
| Order | `asc` or `desc`; the screen pins `asc`. |
| Response | `{ data: SongResource[≤50], links: {first,last,prev,next}, meta: {path, per_page, next_cursor, prev_cursor} }`. |

`sort=title_sort` is not a safe parameter. The list accepts raw column names, but the queue validates
`sort` against the alias keys of `SongBuilder::SORT_COLUMNS_NORMALIZE_MAP`, which does not contain
`title_sort`; the literal value would answer `500` on the queue route. `title` is in the map for both
routes and is the value the client sends.

`meta.next_cursor` is `null` on the last page. A malformed or missing meta means there is no next page,
never an invented cursor.

### 2.2 Summary

```text
GET /api/my-songs/summary
-> { song_count: int, song_length: int }
```

`song_length` is in seconds. The provider requests the list and the summary together with
`Future.wait`, stores both and clears them together on logout. The model parses numbers tolerantly; a
missing or malformed field becomes `0`.

### 2.3 Queue

```text
GET /api/my-songs/queue?sort=title&order=asc&limit=500
-> SongResource[]
```

A flat array, not a paginated envelope. `sort` is required unless `order=rand`; `order` is
`asc|desc|rand` and `limit` is `1..500`, default `500`. The provider omits `sort` when the caller asks
for a random order. The queue route returns the songs in one response; the screen uses it for “Play
all” and “Queue all” so the action does not depend on how many pages the list has loaded.

## 3. Provider

`MySongsProvider` is a `ChangeNotifier` registered in `lib/app_providers.dart`. It holds:

| Field | Meaning |
|---|---|
| `songs` | The loaded pages in server order. |
| `loading` | The first page is being fetched. |
| `loadingMore` | A later page is being fetched. |
| `hasMore` | `meta.next_cursor` was present and non-empty. |
| `nextCursor` | The cursor for the next request. |
| `summary` | `MySongsSummary?` for the header. |
| `error` | The last failure, if any. |

- `load()` replaces the list only after a successful first page. A failure keeps the previous list
  and records `error`, so a pull-to-refresh does not blank the screen.
- `loadMore()` is a no-op while another request runs, when `!hasMore` or when there is no cursor. It
  appends the new page, de-duplicates by `song.id` against the current list and keeps the list on a
  failure. The cursor is not advanced on a failure.
- `queue()` returns a fresh list and never mutates `songs`.
- `reset()` clears every field; the constructor subscribes it to
  `AuthProvider.userLoggedOutStream`, the same seam as the other account-scoped providers.

`Song.fromJson` parses `SongResource`; the layer adds no field and no model of its own beyond the
summary.

## 4. Access and UX

The Library shows “My songs” / “Mis canciones” between “Songs” and “Favorites” only when the signed-in
profile has `manage songs` and is not anonymous. The screen repeats the check before loading the
provider (defence in depth); a direct route hit with a missing or insufficient profile renders the
denied state with a way back to the Library. The backend still filters by owner, so the client check is
a UX gate, not an authorization decision.

| State | What the user sees |
|---|---|
| Initial load | A spinner in the screen body. |
| Empty | “You haven't uploaded any songs yet.” and a button back to the Library. |
| Error | “We couldn't load your songs.” and a retry button. |
| Populated | Collapsing header, summary line, “Play all”, “Queue all” and the song rows. |
| Loading more | A footer spinner with “Loading more songs…”. |
| Denied | The denial message and a button back to the Library. |

The list uses the existing `SliverPlayableList` and `PlayableRow`, so tap-to-play, swipe-to-queue and
the action sheet behave exactly as in “Songs”. The scroll listener asks for the next page 320 logical
pixels before the end; `PullToRefresh` reloads the first page. The summary line reads
“N canciones · X h Y min” through plural-aware ARB strings.

“Play all” fetches the queue with `title`/`asc` and calls `audioHandler.replaceQueue` with autoplay;
“Queue all” uses the same request with `autoPlay: false`. An empty queue is ignored without a crash,
and a failed request shows `mySongsQueueError` in a snackbar. The screen offers no edit or delete.

## 5. Copy

`lib/l10n/app_en.arb` and `lib/l10n/app_es.arb` add `mySongsTitle`, `mySongsEmpty`,
`mySongsEmptyCta`, `mySongsError`, `mySongsRetry`, `mySongsPlayAll`, `mySongsQueueAll`,
`mySongsSummary`, `mySongsDuration`, `mySongsDenied`, `mySongsQueueError` and `mySongsLoadingMore`.
`mySongsSummary` is a plural with `count` and `duration`; `mySongsDuration` is a plural over `hours`
with `minutes`. No user-visible text is hardcoded in the widget.

## 6. Acceptance

1. The first list request carries `cursor=` even when the value is empty, plus `sort=title` and
   `order=asc`; the second carries `cursor=<meta.next_cursor>`.
2. `load()` parses `data`, `meta.next_cursor` and the summary from one `Future.wait`.
3. Duplicate ids inside a page and across pages appear once.
4. `loadMore()` is a no-op without a cursor, on the last page and while another request runs.
5. A failed `loadMore()` keeps `songs`, leaves `nextCursor` unchanged and exposes `error`.
6. `queue()` sends exactly `sort`, `order` and `limit`; it does not modify `songs`.
7. Logging out clears `songs`, `summary`, `nextCursor`, `hasMore` and `error`.
8. A profile without `manage songs`, or an anonymous session, never loads the screen and sees the
   denied state; the Library entry is absent for the same profiles.
9. Loading, empty, error, populated and denied each render without a blank screen; retry repeats the
   request and the loading-more footer appears while a page loads.
10. “Play all” calls `queue()` and replaces the playback queue with autoplay; “Queue all” does so
    without autoplay; a failure is visible.

## 7. Central files

| Area | Files |
|---|---|
| Model | `lib/models/my_songs_summary.dart`, `lib/models/models.dart` |
| Provider | `lib/providers/my_songs_provider.dart`, `lib/providers/providers.dart`, `lib/app_providers.dart` |
| Screen | `lib/ui/screens/my_songs.dart`, `lib/ui/screens/screens.dart`, `lib/ui/screens/library.dart` |
| Navigation | `lib/router.dart`, `lib/utils/route_state.dart` |
| Copy | `lib/l10n/app_en.arb`, `lib/l10n/app_es.arb` |
| Tests | `test/providers/my_songs_provider_test.dart`, `test/ui/screens/my_songs_test.dart`, `test/utils/route_state_test.dart` |

The layer consumes `web main` @ `88e0cf300` as recorded in [`../api-contract.md`](../api-contract.md)
§9. It adds no backend item and no `web` change.
