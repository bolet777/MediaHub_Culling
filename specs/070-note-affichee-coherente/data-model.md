# Data Model — slice 070

Aucune table ni migration.

```swift
public struct NoteSourcesSnapshot: Equatable, Sendable {
    public var ratings: [Int64: PhotoRating]
    public var clears: [Int64: String]
    public var fileRatings: [Int64: FileRatingRead]
    public var sync: [Int64: RatingSyncState]
    public var fileWrites: [Int64: FileWriteRecord]
}
```

Lu par les fonctions `fetch…` existantes, dans une même lecture.
