/// A verified run of plaintext bytes [start]..[end] (inclusive) of a large
/// media object whose full length is [total].
class ChunkSlice {
  const ChunkSlice({
    required this.start,
    required this.end,
    required this.total,
    required this.bytes,
  });

  final int start;
  final int end;
  final int total;
  final List<int> bytes;
}
