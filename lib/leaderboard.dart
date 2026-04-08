// leaderboard.dart — responsive for 1080×1920 portrait screens
// Key change: on screens narrower than 700 px the layout switches from
// a side-by-side Row to a vertical Column (rankings on top, stats below).
// All internal logic is unchanged.
import 'audio_service.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart';

const _navy      = Color(0xFF1560BD);
const _navy2     = Color(0xFF1252A8);
const _blue      = Color(0xFF1A6FD4);
const _gold      = Color(0xFFF7C600);
const _goldDark  = Color(0xFFE6B400);
const _easy      = Color(0xFF22C55E);
const _average   = Color(0xFFF59E0B);
const _difficult = Color(0xFFEF4444);
const _purple    = Color(0xFF656BE6);
const _orange    = Color(0xFFE6833A);
const _cardBg    = Color(0x18FFFFFF);
const _cardBorder= Color(0x26FFFFFF);

class Leaderboard extends StatefulWidget {
  final String currentUserId;
  final String userAvatar;
  final String username;

  const Leaderboard({
    super.key,
    required this.currentUserId,
    required this.userAvatar,
    required this.username,
  });

  @override
  State<Leaderboard> createState() => _LeaderboardState();
}

class _LeaderboardState extends State<Leaderboard> {
  final String baseUrl = "http://localhost:8000";

  String selectedGame       = "badges";
  String selectedDifficulty = "EASY";
  String selectedCategory   = "Solar System";
  bool   isLoading          = true;

  int    _playerStars    = 0;
  String _playerTier     = 'Beginner';
  String _playerTierIcon = '⭐';
  bool   _showTierInfo   = false;

  Map<String, dynamic>? _memoryMatchStats;
  Map<String, dynamic>? _puzzleStats;

  List<Map<String, dynamic>> leaderboardData = [];

  int _currentBadgeDifficultyIndex  = 0;
  int _currentMemoryDifficultyIndex = 0;
  int _currentPuzzleDifficultyIndex = 0;
  int _currentPuzzleCategoryIndex   = 0;

  final List<String> _badgeDifficulties        = ['Easy', 'Average', 'Difficult'];
  final List<String> _gameDifficulties         = ['EASY', 'AVERAGE', 'DIFFICULT'];
  final List<String> _gameDifficultiesDisplay  = ['Easy', 'Average', 'Difficult'];
  final List<String> _puzzleCategories = [
    "Solar System", "Scientists", "The Human Body",
    "Animals", "Geometry", "Starbooks",
  ];
  final List<String> _puzzleCategoriesShort = [
    'Solar', 'Sci.', 'Body', 'Anim.', 'Geo.', 'Books',
  ];

  Map<String, dynamic> _badgeCounts = {
    'easy_count': 0, 'average_count': 0, 'difficult_count': 0,
  };

  final PageController _badgePageController = PageController();

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
    _loadPlayerStars();
    _loadBadgeData();
    _loadSidePanelStats();
  }

  @override
  void dispose() {
    _badgePageController.dispose();
    super.dispose();
  }

  // ─── data loaders ─────────────────────────────────────────────────────────

  Future<void> _loadPlayerStars() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/players/${widget.currentUserId}/stars'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            _playerStars    = data['data']?['total_stars']             ?? 0;
            _playerTier     = data['data']?['current_tier']?['tier']   ?? 'Beginner';
            _playerTierIcon = data['data']?['current_tier']?['icon']   ?? '⭐';
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading player stars: $e');
    }
  }

  Future<void> _loadBadgeData() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/players/${widget.currentUserId}/badges'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            _badgeCounts = {
              'easy_count':      data['easy_count']      ?? 0,
              'average_count':   data['average_count']   ?? 0,
              'difficult_count': data['difficult_count'] ?? 0,
            };
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading badge data: $e');
    }
  }

  Future<void> _loadSidePanelStats() async {
    await _fetchMemoryMatchStat();
    await _fetchPuzzleStat();
  }

  Future<void> _fetchMemoryMatchStat() async {
    final difficulty = _gameDifficulties[_currentMemoryDifficultyIndex];
    try {
      final response = await http.get(Uri.parse(
        '$baseUrl/api/game/fastest-time/${widget.currentUserId}/memory_match/$difficulty',
      ));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) setState(() => _memoryMatchStats = data['data']);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading memory match stat: $e');
    }
  }

  Future<void> _fetchPuzzleStat() async {
    final difficulty = _gameDifficulties[_currentPuzzleDifficultyIndex];
    final category   = _puzzleCategories[_currentPuzzleCategoryIndex];
    try {
      final response = await http.get(Uri.parse(
        '$baseUrl/api/game/fastest-time/${widget.currentUserId}/puzzle/$difficulty'
            '?category=${Uri.encodeComponent(category)}',
      ));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) setState(() => _puzzleStats = data['data']);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading puzzle stat: $e');
    }
  }

  Future<void> _loadLeaderboard() async {
    setState(() => isLoading = true);
    try {
      switch (selectedGame) {
        case "badges":            await _loadBadgesLeaderboard();      break;
        case "stars":             await _loadStarsLeaderboard();       break;
        case "whiz_memory_match":
        case "whiz_puzzle":       await _loadFastestTimeLeaderboard(); break;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading leaderboard: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _loadBadgesLeaderboard() async {
    final url = "$baseUrl/api/leaderboard?mode=challenge&limit=20";
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            leaderboardData =
                List<Map<String, dynamic>>.from(data['users'] ?? []).take(20).toList();
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error in _loadBadgesLeaderboard: $e');
    }
  }

  Future<void> _loadStarsLeaderboard() async {
    final url = "$baseUrl/api/stars/leaderboard?limit=20";
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            leaderboardData =
                List<Map<String, dynamic>>.from(data['data'] ?? []).take(20).toList();
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error in _loadStarsLeaderboard: $e');
    }
  }

  Future<void> _loadFastestTimeLeaderboard() async {
    final gameType = selectedGame == "whiz_memory_match" ? "memory_match" : "puzzle";
    String url =
        "$baseUrl/api/game/fastest-times/leaderboard?game_type=$gameType&difficulty=$selectedDifficulty&limit=50";
    if (gameType == "puzzle") {
      url += "&category=${Uri.encodeComponent(selectedCategory)}";
    }
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            leaderboardData = List<Map<String, dynamic>>.from(data['data'] ?? []);
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error in _loadFastestTimeLeaderboard: $e');
    }
  }

  // ─── helpers ──────────────────────────────────────────────────────────────

  String _extractId(dynamic idValue) {
    if (idValue is Map) {
      if (idValue.containsKey('\$oid')) return idValue['\$oid'].toString();
      if (idValue.containsKey('oid'))  return idValue['oid'].toString();
    }
    return idValue?.toString() ?? '';
  }

  String _formatTime(int? seconds) {
    if (seconds == null) return '--:--';
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return "${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}";
  }

  Color _getCurrentGameColor() {
    switch (selectedGame) {
      case "badges":            return _gold;
      case "stars":             return _average;
      case "whiz_memory_match": return _purple;
      case "whiz_puzzle":       return _orange;
      default:                  return _gold;
    }
  }

  Color _getButtonColor(String gameId) {
    switch (gameId) {
      case "badges":            return _gold;
      case "stars":             return _average;
      case "whiz_memory_match": return _purple;
      case "whiz_puzzle":       return _orange;
      default:                  return _gold;
    }
  }

  int _getBadgeCount() {
    switch (_currentBadgeDifficultyIndex) {
      case 0:  return _badgeCounts['easy_count']      ?? 0;
      case 1:  return _badgeCounts['average_count']   ?? 0;
      case 2:  return _badgeCounts['difficult_count'] ?? 0;
      default: return 0;
    }
  }

  // ─── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    // True portrait: height significantly taller than width (phone/tablet portrait)
    // For 1080×1920 we still want side-by-side; only go vertical on very narrow screens
    final isNarrow = screenWidth < 600;

    return Scaffold(
      backgroundColor: const Color(0xFF1560BD),
      body: SafeArea(
        child: isNarrow
            // ── VERY NARROW: stack vertically ──
            ? Column(
                children: [
                  Expanded(flex: 6, child: _buildRankingsPanel()),
                  SizedBox(
                    height: screenHeight * 0.38,
                    child: _buildUserStatsPanel(),
                  ),
                ],
              )
            // ── WIDE (landscape AND 1080×1920 portrait): side by side ──
            // Rankings panel expands; personal panel stays fixed width
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildRankingsPanel()),
                  SizedBox(
                    width: screenWidth < 900 ? screenWidth * 0.36 : 340,
                    child: _buildUserStatsPanel(),
                  ),
                ],
              ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // LEFT – Rankings panel
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildRankingsPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Center(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: const [
                Text(
                  'LEADERBOARD',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 1.2),
                ),
                Text(
                  'See how you rank against other Whiz Champions!',
                  style: TextStyle(fontSize: 11, color: Color(0x99FFFFFF)),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 10, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildGameButton("Badges", "badges"),
                          _buildGameButton("Stars", "stars"),
                        ],
                      ),
                      Row(
                        children: [
                          _buildFilterDropdowns(),
                          const SizedBox(width: 4),
                          Tooltip(
                            message: 'Refresh',
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () async {
                                  try { await AudioService().playClickSound(); } catch (_) {}
                                  _loadLeaderboard();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('Refreshing leaderboard…'),
                                          duration: Duration(seconds: 1)),
                                    );
                                  }
                                },
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(10)),
                                  child: const Icon(Icons.refresh_rounded,
                                      size: 18, color: Color(0xFF64748B)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Container(
                    height: 2.5,
                    decoration: BoxDecoration(
                        color: _getCurrentGameColor(),
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildTableHeader(),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: isLoading
                      ? Center(
                          child: CircularProgressIndicator(
                              color: _getCurrentGameColor(), strokeWidth: 2.5))
                      : leaderboardData.isEmpty
                          ? const Center(
                              child: Text('No rankings available yet.',
                                  style: TextStyle(
                                      color: Color(0xFF94A3B8), fontSize: 14)))
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                              itemCount: leaderboardData.length,
                              itemBuilder: (context, index) {
                                final player = leaderboardData[index];
                                final rank = index + 1;
                                final playerId = _extractId(
                                    player['player_id'] ?? player['id'] ?? player['_id']);
                                return _buildRankingRow(
                                    player, rank, playerId == widget.currentUserId);
                              },
                            ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGameButton(String label, String gameId) {
    final isSelected = selectedGame == gameId;
    final color      = _getButtonColor(gameId);
    final isLight    = color.computeLuminance() > 0.5;
    final textColor  = isSelected
        ? (isLight ? Colors.black87 : Colors.white)
        : const Color(0xFF64748B);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () async {
          try { await AudioService().playClickSound(); } catch (_) {}
          setState(() {
            selectedGame       = gameId;
            leaderboardData    = [];
            selectedDifficulty = "EASY";
            selectedCategory   = "Solar System";
          });
          _loadLeaderboard();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? color : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
                color: isSelected ? color : const Color(0xFFE2E8F0), width: 1.5),
          ),
          child: Text(label,
              style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 12,
                  color: textColor)),
        ),
      ),
    );
  }

  Widget _buildFilterDropdowns() {
    final color = _getCurrentGameColor();
    if (selectedGame == "badges" || selectedGame == "stars") {
      return const SizedBox.shrink();
    }
    if (selectedGame == "whiz_memory_match") {
      return _buildDropdown(
        value: selectedDifficulty,
        items: ["EASY", "AVERAGE", "DIFFICULT"],
        labels: ["Easy", "Average", "Difficult"],
        onChanged: (v) {
          if (v != null) {
            setState(() => selectedDifficulty = v);
            _loadLeaderboard();
          }
        },
        color: color,
      );
    }
    if (selectedGame == "whiz_puzzle") {
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildDropdown(
            value: selectedCategory,
            items: ["Solar System", "Scientists", "The Human Body",
              "Animals", "Geometry", "Starbooks"],
            onChanged: (v) {
              if (v != null) {
                setState(() => selectedCategory = v);
                _loadLeaderboard();
              }
            },
            color: color,
            width: 130,
          ),
          _buildDropdown(
            value: selectedDifficulty,
            items: ["EASY", "AVERAGE", "DIFFICULT"],
            labels: ["Easy", "Average", "Difficult"],
            onChanged: (v) {
              if (v != null) {
                setState(() => selectedDifficulty = v);
                _loadLeaderboard();
              }
            },
            color: color,
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildDropdown({
    required String value,
    required List<String> items,
    List<String>? labels,
    required void Function(String?) onChanged,
    required Color color,
    double width = 110,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.5),
      ),
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        isDense: true,
        underline: const SizedBox(),
        icon: Icon(Icons.keyboard_arrow_down, size: 15, color: color),
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(12),
        items: items.asMap().entries.map((e) {
          final label = labels != null ? labels[e.key] : e.value;
          return DropdownMenuItem(
            value: e.value,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B))),
          );
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildTableHeader() {
    final color   = _getCurrentGameColor();
    final isLight = color.computeLuminance() > 0.5;
    final textC   = isLight ? Colors.black87 : Colors.white;

    Widget col(String text, {int flex = 1}) => Expanded(
      flex: flex,
      child: Center(
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: textC,
                fontWeight: FontWeight.w800,
                fontSize: 10,
                letterSpacing: 0.5)),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          SizedBox(
              width: 38,
              child: Center(
                  child: Text("RANK",
                      style: TextStyle(
                          color: textC,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.5)))),
          const SizedBox(width: 10),
          Expanded(
              flex: 3,
              child: Text("PLAYER",
                  style: TextStyle(
                      color: textC,
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                      letterSpacing: 0.5))),
          if (selectedGame == "badges") ...[
            col("TOTAL"),
            col("EASY"),
            col("AVG"),
            col("DIFF"),
          ] else if (selectedGame == "stars") ...[
            col("STARS"),
            col("TIER", flex: 2),
          ] else ...[
            col("TIME"),
            SizedBox(
                width: 60,
                child: Center(
                    child: Text("MOVES",
                        style: TextStyle(
                            color: textC,
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                            letterSpacing: 0.5)))),
          ],
        ],
      ),
    );
  }

  Widget _buildRankingRow(
      Map<String, dynamic> player, int rank, bool isCurrentUser) {
    return StatefulBuilder(
      builder: (context, setRowState) {
        bool isHovered = false;
        return StatefulBuilder(
          builder: (context, setHover) {
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setHover(() => isHovered = true),
              onExit: (_) => setHover(() => isHovered = false),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.only(bottom: 5),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isCurrentUser
                      ? _gold.withValues(alpha: isHovered ? 0.14 : 0.08)
                      : isHovered
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCurrentUser
                        ? _gold.withValues(alpha: isHovered ? 0.6 : 0.45)
                        : isHovered
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFFE2E8F0),
                    width: isCurrentUser ? 1.5 : (isHovered ? 1.5 : 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(width: 38, child: _buildRankBadge(rank)),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: _getRankColor(rank), width: 2),
                              color: const Color(0xFFE2E8F0),
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                player['avatar'] ??
                                    "assets/images-avatars/Adventurer.png",
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person,
                                    color: Color(0xFF85B7EB),
                                    size: 20),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  player['username'] ??
                                      player['player_username'] ??
                                      'Unknown',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isCurrentUser
                                          ? _goldDark
                                          : const Color(0xFF1E293B)),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (isCurrentUser)
                                  Container(
                                    margin: const EdgeInsets.only(top: 2),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                        color: _gold,
                                        borderRadius:
                                            BorderRadius.circular(6)),
                                    child: const Text("YOU",
                                        style: TextStyle(
                                            fontSize: 8,
                                            fontWeight: FontWeight.w900,
                                            color: _navy,
                                            letterSpacing: 0.8)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (selectedGame == "badges") ...[
                      Expanded(
                          child: _stat(
                              "${(player['easy_count'] ?? 0) + (player['average_count'] ?? 0) + (player['difficult_count'] ?? 0)}",
                              const Color(0xFF1E293B),
                              bold: true)),
                      Expanded(
                          child: _stat(
                              "${player['easy_count'] ?? 0}", _easy)),
                      Expanded(
                          child: _stat(
                              "${player['average_count'] ?? 0}", _average)),
                      Expanded(
                          child: _stat(
                              "${player['difficult_count'] ?? 0}", _difficult)),
                    ] else if (selectedGame == "stars") ...[
                      Expanded(
                          child: _stat(
                              "${player['stars'] ?? 0}", _gold, bold: true)),
                      Expanded(
                        flex: 2,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _average.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color:
                                      _average.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              '${player['tier'] ?? ''}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _average),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      Expanded(
                          child: _stat(
                              _formatTime(player['time_seconds']),
                              const Color(0xFF1E293B))),
                      SizedBox(
                          width: 60,
                          child: _stat("${player['moves'] ?? 0}",
                              const Color(0xFF1E293B))),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // RIGHT – User stats panel
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildUserStatsPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
      ),
      child: Column(
        children: [
          _buildCompactUserProfile(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStarsSection(),
                  const SizedBox(height: 8),
                  Expanded(flex: 2, child: _buildBadgesSection()),
                  const SizedBox(height: 8),
                  Expanded(
                    flex: 3,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildMemoryMatchCard()),
                        const SizedBox(width: 8),
                        Expanded(child: _buildPuzzleCard()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactUserProfile() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4FF),
        borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(22), topRight: Radius.circular(22)),
        border: const Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: _gold, width: 3)),
            child: ClipOval(
              child: Image.asset(widget.userAvatar, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.person, size: 32, color: Color(0xFF85B7EB))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.username,
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1E293B)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _gold.withValues(alpha: 0.5))),
                  child: Text('Your Stats',
                      style: TextStyle(
                          fontSize: 10, color: _gold, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStarsSection() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _average.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('STARS',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.8)),
                const SizedBox(height: 2),
                Text('$_playerStars',
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1E293B),
                        height: 1)),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                    color: _average.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _average.withValues(alpha: 0.5))),
                child: Text(_playerTier,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w800, color: _average)),
              ),
              const SizedBox(width: 5),
              _TierInfoButton(average: _average, showTierPopup: _showTierPopup),
            ],
          ),
        ],
      ),
    );
  }

  void _showTierPopup(BuildContext btnContext) {
    final RenderBox box = btnContext.findRenderObject() as RenderBox;
    final Offset offset = box.localToGlobal(Offset.zero);
    final Size screenSize = MediaQuery.of(btnContext).size;
    const double popupWidth = 200;
    const double popupHeight = 220;
    double top = offset.dy - popupHeight - 8;
    if (top < 8) top = offset.dy + box.size.height + 8;
    double right = screenSize.width - offset.dx - box.size.width;
    if (right < 8) right = 8;

    showDialog(
      context: btnContext,
      barrierColor: Colors.transparent,
      builder: (ctx) {
        return Stack(
          children: [
            GestureDetector(
              onTap: () => Navigator.of(ctx).pop(),
              child: Container(color: Colors.transparent),
            ),
            Positioned(
              top: top,
              right: right,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: popupWidth,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.10),
                          blurRadius: 14,
                          offset: const Offset(0, 4))
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        const Text('STAR TIERS',
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF94A3B8),
                                letterSpacing: 0.8)),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.of(ctx).pop(),
                          child: const Icon(Icons.close_rounded,
                              size: 12, color: Color(0xFF94A3B8)),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      const SizedBox(height: 6),
                      _buildTierRow('', 'Beginner', '0', '49', const Color(0xFFCBD5E1)),
                      const SizedBox(height: 4),
                      _buildTierRow('', 'Bronze', '50', '99', const Color(0xFFCD7F32)),
                      const SizedBox(height: 4),
                      _buildTierRow('', 'Silver', '100', '249', const Color(0xFFC0C0C0)),
                      const SizedBox(height: 4),
                      _buildTierRow('', 'Gold', '250', '499', const Color(0xFFFFD700)),
                      const SizedBox(height: 4),
                      _buildTierRow('', 'Platinum', '500', '999', const Color(0xFFB8B0D0)),
                      const SizedBox(height: 4),
                      _buildTierRow('', 'Diamond', '1000+', '', const Color(0xFF67E8F9)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBadgesSection() {
    final easy      = _badgeCounts['easy_count']      ?? 0;
    final average   = _badgeCounts['average_count']   ?? 0;
    final difficult = _badgeCounts['difficult_count'] ?? 0;
    final total     = easy + average + difficult;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _gold.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: [
                const Text('BADGES',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.8)),
                const Spacer(),
                Text('$total total',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w800, color: _gold)),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Row(
              children: [
                _badgeDiffTile('Easy', '$easy', _easy,
                    'assets/images-badges/whiz-ready.png'),
                _badgeDiffTile('Average', '$average', _average,
                    'assets/images-badges/whiz-happy.png'),
                _badgeDiffTile('Difficult', '$difficult', _difficult,
                    'assets/images-badges/whiz-achiever.png'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTierRow(
      String icon, String tier, String from, String to, Color color) {
    final rangeText = to.isEmpty ? '$from stars' : '$from – $to stars';
    return Row(
      children: [
        Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Expanded(
          child: Text(tier,
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w700, color: color)),
        ),
        Text(rangeText,
            style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w500,
                color: Color(0xFF94A3B8))),
      ],
    );
  }

  Widget _badgeDiffTile(
      String label, String count, Color color, String imagePath) {
    return Expanded(
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.12),
                border: Border.all(
                    color: color.withValues(alpha: 0.35), width: 1.5)),
            child: ClipOval(
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Image.asset(imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) =>
                        Icon(Icons.military_tech_rounded, color: color, size: 22)),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(count,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w900, color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }

  Widget _buildMemoryMatchCard() {
    const accentColor = _purple;
    final diff    = _gameDifficultiesDisplay[_currentMemoryDifficultyIndex];
    final timeStr = _formatTime(_memoryMatchStats?['time_seconds']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.grid_view_rounded, color: accentColor, size: 16),
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text('MEMORY',
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF94A3B8),
                        letterSpacing: 0.6)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(timeStr,
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B), height: 1),
              textAlign: TextAlign.center),
          const Text('fastest time',
              style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Center(
            child: _difficultyPicker(
              diff: diff,
              accentColor: accentColor,
              onLeft: () {
                setState(() {
                  _currentMemoryDifficultyIndex =
                      (_currentMemoryDifficultyIndex - 1 + _gameDifficulties.length) %
                          _gameDifficulties.length;
                  _memoryMatchStats = null;
                });
                _fetchMemoryMatchStat();
              },
              onRight: () {
                setState(() {
                  _currentMemoryDifficultyIndex =
                      (_currentMemoryDifficultyIndex + 1) % _gameDifficulties.length;
                  _memoryMatchStats = null;
                });
                _fetchMemoryMatchStat();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPuzzleCard() {
    const accentColor = _orange;
    final diff    = _gameDifficultiesDisplay[_currentPuzzleDifficultyIndex];
    final timeStr = _formatTime(_puzzleStats?['time_seconds']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accentColor.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.extension_rounded, color: accentColor, size: 16),
              ),
              const SizedBox(width: 8),
              const Text('PUZZLE',
                  style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF94A3B8),
                      letterSpacing: 0.6)),
            ],
          ),
          const SizedBox(height: 8),
          Text(timeStr,
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1E293B), height: 1),
              textAlign: TextAlign.center),
          const Text('fastest time',
              style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: List.generate(_puzzleCategories.length, (i) {
              final isSelected = i == _currentPuzzleCategoryIndex;
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _currentPuzzleCategoryIndex = i;
                      _puzzleStats = null;
                    });
                    _fetchPuzzleStat();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: isSelected ? accentColor : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: isSelected ? accentColor : const Color(0xFFCBD5E1)),
                    ),
                    child: Text(_puzzleCategoriesShort[i],
                        style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? Colors.white : const Color(0xFF64748B))),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Center(
            child: _difficultyPicker(
              diff: diff,
              accentColor: accentColor,
              onLeft: () {
                setState(() {
                  _currentPuzzleDifficultyIndex =
                      (_currentPuzzleDifficultyIndex - 1 + _gameDifficulties.length) %
                          _gameDifficulties.length;
                  _puzzleStats = null;
                });
                _fetchPuzzleStat();
              },
              onRight: () {
                setState(() {
                  _currentPuzzleDifficultyIndex =
                      (_currentPuzzleDifficultyIndex + 1) % _gameDifficulties.length;
                  _puzzleStats = null;
                });
                _fetchPuzzleStat();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _difficultyPicker({
    required String diff,
    required Color accentColor,
    required VoidCallback onLeft,
    required VoidCallback onRight,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onLeft,
              child: Container(
                width: 20,
                height: 18,
                color: accentColor,
                child: const Icon(Icons.chevron_left, size: 12, color: Colors.white),
              ),
            ),
          ),
          Container(
            height: 18,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            color: accentColor.withValues(alpha: 0.18),
            child: Center(
              child: Text(diff,
                  style: TextStyle(
                      fontSize: 9, fontWeight: FontWeight.w800, color: accentColor)),
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onRight,
              child: Container(
                width: 20,
                height: 18,
                color: accentColor,
                child: const Icon(Icons.chevron_right, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, Color color, {bool bold = false}) {
    return Center(
      child: Text(value,
          style: TextStyle(
              fontSize: bold ? 15 : 13,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              color: color)),
    );
  }

  Widget _buildRankBadge(int rank) {
    final bg = _getRankColor(rank);
    if (rank <= 3) {
      final medals = ['🥇', '🥈', '🥉'];
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
            color: bg.withValues(alpha: 0.20),
            shape: BoxShape.circle,
            border: Border.all(color: bg, width: 2)),
        child: Center(
            child: Text(medals[rank - 1],
                style: const TextStyle(fontSize: 18))),
      );
    }
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Center(
          child: Text('$rank',
              style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w800,
                  fontSize: 13))),
    );
  }

  Color _getRankColor(int rank) {
    switch (rank) {
      case 1:  return const Color(0xFFFFD700);
      case 2:  return const Color(0xFFC0C0C0);
      case 3:  return const Color(0xFFCD7F32);
      default: return const Color(0xFFCBD5E1);
    }
  }
}

// ── Hover-triggered tier info button ──────────────────────────────────────────
class _TierInfoButton extends StatefulWidget {
  final Color average;
  final void Function(BuildContext) showTierPopup;

  const _TierInfoButton({required this.average, required this.showTierPopup});

  @override
  State<_TierInfoButton> createState() => _TierInfoButtonState();
}

class _TierInfoButtonState extends State<_TierInfoButton> {
  OverlayEntry? _entry;
  final _key = GlobalKey();

  static const _tiers = [
    ('Beginner', '0',     '49',  Color(0xFFCBD5E1)),
    ('Bronze',   '50',    '99',  Color(0xFFCD7F32)),
    ('Silver',   '100',   '249', Color(0xFFC0C0C0)),
    ('Gold',     '250',   '499', Color(0xFFFFD700)),
    ('Platinum', '500',   '999', Color(0xFFB8B0D0)),
    ('Diamond',  '1000+', '',    Color(0xFF67E8F9)),
  ];

  void _show() {
    if (_entry != null) return;
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);

    _entry = OverlayEntry(builder: (_) => Positioned(
      left: offset.dx - 185,
      top: offset.dy - 200,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 210,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 14,
                  offset: const Offset(0, 4))
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('STAR TIERS',
                  style: TextStyle(
                      fontSize: 9, fontWeight: FontWeight.w800,
                      color: Color(0xFF94A3B8), letterSpacing: 0.8)),
              const SizedBox(height: 6),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 6),
              ..._tiers.map((t) {
                final name  = t.$1;
                final from  = t.$2;
                final to    = t.$3;
                final color = t.$4;
                final range = to.isEmpty ? '$from stars' : '$from – $to stars';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(name,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: color)),
                      ),
                      Text(range,
                          style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF94A3B8))),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    ));

    Overlay.of(context).insert(_entry!);
  }

  void _hide() {
    _entry?.remove();
    _entry = null;
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _show(),
      onExit: (_) => _hide(),
      child: Container(
        key: _key,
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          color: widget.average.withValues(alpha: 0.15),
          shape: BoxShape.circle,
          border: Border.all(color: widget.average, width: 1.2),
        ),
        child: Center(
          child: Text('i',
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: widget.average,
                  fontStyle: FontStyle.normal,
                  fontFamily: 'Poppins',
                  height: 1.0)),
        ),
      ),
    );
  }
}