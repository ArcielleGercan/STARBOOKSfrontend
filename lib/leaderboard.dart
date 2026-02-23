import 'audio_service.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart';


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

  String selectedGame = "whiz_challenge";
  String selectedDifficulty = "EASY";
  String selectedCategory = "Solar System";
  bool isLoading = true;

  // Player's star count
  int _playerStars = 0;

  // User stats for side panel — loaded separately per game type
  Map<String, dynamic>? _memoryMatchStats; // fastest time for memory match
  Map<String, dynamic>? _puzzleStats;      // fastest time for puzzle
  int _battleGoldMedals = 0;

  // Leaderboard data
  List<Map<String, dynamic>> leaderboardData = [];

  // Badge section (Challenge mode, cumulative)
  int _currentBadgeDifficultyIndex = 0;
  final List<String> _badgeDifficulties = ['Easy', 'Average', 'Difficult'];
  Map<String, dynamic> _badgeCounts = {
    'easy_count': 0,
    'average_count': 0,
    'difficult_count': 0,
  };
  final PageController _badgePageController = PageController();

  // Side-panel difficulty/category navigation (independent of main leaderboard filter)
  int _currentMemoryDifficultyIndex = 0;
  int _currentPuzzleDifficultyIndex = 0;
  int _currentPuzzleCategoryIndex = 0;
  final List<String> _gameDifficulties = ['EASY', 'AVERAGE', 'DIFFICULT'];
  final List<String> _gameDifficultiesDisplay = ['Easy', 'Average', 'Difficult'];
  final List<String> _puzzleCategories = [
    "Solar System",
    "Scientists",
    "The Human Body",
    "Animals",
    "Geometry",
    "Starbooks",
  ];

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
    _loadPlayerStars();
    _loadBadgeData();
    _loadSidePanelStats();
    _loadBattleMedals();
  }

  @override
  void dispose() {
    _badgePageController.dispose();
    super.dispose();
  }

  // ─── Data loaders ────────────────────────────────────────────────────────────

  Future<void> _loadPlayerStars() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/players/${widget.currentUserId}/stars'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        // Response structure: { success: true, data: { total_stars: N, ... } }
        if (data['success'] == true && mounted) {
          setState(() {
            _playerStars = data['data']?['total_stars'] ?? 0;
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading player stars: $e');
    }
  }

  Future<void> _loadBadgeData() async {
    try {
      // Correct route: /api/players/{playerId}/badges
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

  /// Load the current player's personal fastest times for the side panel.
  Future<void> _loadSidePanelStats() async {
    await _fetchMemoryMatchStat();
    await _fetchPuzzleStat();
  }

  Future<void> _fetchMemoryMatchStat() async {
    final difficulty = _gameDifficulties[_currentMemoryDifficultyIndex];
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/api/game/fastest-time/${widget.currentUserId}/memory_match/$difficulty',
        ),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _memoryMatchStats = data['data'];
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading memory match stat: $e');
    }
  }

  Future<void> _fetchPuzzleStat() async {
    final difficulty = _gameDifficulties[_currentPuzzleDifficultyIndex];
    final category = _puzzleCategories[_currentPuzzleCategoryIndex];
    try {
      final response = await http.get(
        Uri.parse(
          '$baseUrl/api/game/fastest-time/${widget.currentUserId}/puzzle/$difficulty'
              '?category=${Uri.encodeComponent(category)}',
        ),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            _puzzleStats = data['data'];
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading puzzle stat: $e');
    }
  }

  Future<void> _loadBattleMedals() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/api/player/${widget.currentUserId}/medals'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && mounted) {
          setState(() {
            _battleGoldMedals = data['medals']?['gold_medals'] ?? 0;
          });
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading medals: $e');
    }
  }

  Future<void> _loadLeaderboard() async {
    setState(() => isLoading = true);
    try {
      if (selectedGame == "whiz_challenge" || selectedGame == "whiz_battle") {
        await _loadQuizLeaderboard();
      } else if (selectedGame == "whiz_memory_match" || selectedGame == "whiz_puzzle") {
        await _loadFastestTimeLeaderboard();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error loading leaderboard: $e');
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _loadQuizLeaderboard() async {
    final mode = selectedGame == "whiz_challenge" ? "challenge" : "battle";
    final url  = "$baseUrl/api/leaderboard?mode=$mode&limit=20";

    try {
      if (kDebugMode) debugPrint('Quiz leaderboard URL: $url');
      final response = await http.get(Uri.parse(url));
      if (kDebugMode) debugPrint('Response: ${response.statusCode} ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          final List<dynamic> users = data['users'] ?? [];
          if (mounted) {
            setState(() {
              leaderboardData = List<Map<String, dynamic>>.from(users).take(20).toList();
            });
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Error in _loadQuizLeaderboard: $e');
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
      if (kDebugMode) debugPrint('Fastest time URL: $url');
      final response = await http.get(Uri.parse(url));
      if (kDebugMode) debugPrint('Response: ${response.statusCode} ${response.body}');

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

  // ─── Helpers ─────────────────────────────────────────────────────────────────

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
      case "whiz_memory_match": return const Color(0xFF656BE6);
      case "whiz_challenge":    return const Color(0xFFFDD000);
      case "whiz_battle":       return const Color(0xFFC571E2);
      case "whiz_puzzle":       return const Color(0xFFE6833A);
      default:                  return const Color(0xFF046EB8);
    }
  }

  String _getBadgeImagePath(int badgeIndex) {
    switch (_currentBadgeDifficultyIndex) {
      case 0:  return 'assets/images-badges/whiz-ready.png';
      case 1:  return 'assets/images-badges/whiz-happy.png';
      case 2:  return 'assets/images-badges/whiz-achiever.png';
      default: return 'assets/images-badges/whiz-ready.png';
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

  // ─── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _getCurrentGameColor(),
      body: SafeArea(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          color: _getCurrentGameColor(),
          child: Row(
            children: [
              Expanded(flex: 7, child: _buildRankingsPanel()),
              Expanded(flex: 3, child: _buildUserStatsPanel()),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Rankings panel ──────────────────────────────────────────────────────────

  Widget _buildRankingsPanel() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          child: const Text(
            "LEADERBOARD",
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: 2,
              shadows: [Shadow(color: Colors.black26, offset: Offset(0, 2), blurRadius: 4)],
            ),
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              children: [
                // Game type buttons + filter dropdowns + refresh
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildGameButton("Whiz Challenge", "whiz_challenge"),
                          _buildGameButton("Whiz Battle",    "whiz_battle"),
                          _buildGameButton("Memory Match",   "whiz_memory_match"),
                          _buildGameButton("Whiz Puzzle",    "whiz_puzzle"),
                        ],
                      ),
                      Row(
                        children: [
                          _buildFilterDropdowns(),
                          const SizedBox(width: 12),
                          IconButton(
                            onPressed: () async {
                              try { await AudioService().playClickSound(); } catch (_) {}
                              _loadLeaderboard();
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Refreshing leaderboard...'),
                                    duration: Duration(seconds: 1),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.refresh, size: 24),
                            tooltip: 'Refresh',
                            color: const Color(0xFF046EB8),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Divider bar
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _getCurrentGameColor(),
                        const Color(0xFFFDD000),
                        _getCurrentGameColor(),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),

                _buildTableHeader(),
                const SizedBox(height: 12),

                Expanded(
                  child: isLoading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF046EB8)))
                      : leaderboardData.isEmpty
                      ? const Center(
                    child: Text(
                      "No rankings available",
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  )
                      : ListView.builder(
                    itemCount: leaderboardData.length,
                    itemBuilder: (context, index) {
                      final player = leaderboardData[index];
                      final rank   = index + 1;
                      final playerId = _extractId(
                        player['player_id'] ?? player['id'] ?? player['_id'],
                      );
                      return _buildRankingRow(
                        player,
                        rank,
                        playerId == widget.currentUserId,
                      );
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

    Color gameColor() {
      switch (gameId) {
        case "whiz_memory_match": return const Color(0xFF656BE6);
        case "whiz_challenge":    return const Color(0xFFFDD000);
        case "whiz_battle":       return const Color(0xFFC571E2);
        case "whiz_puzzle":       return const Color(0xFFE6833A);
        default:                  return const Color(0xFF046EB8);
      }
    }

    final color = gameColor();

    return ElevatedButton(
      onPressed: () async {
        try { await AudioService().playClickSound(); } catch (_) {}
        setState(() {
          selectedGame       = gameId;
          leaderboardData    = [];
          // Reset filters to defaults when switching game type
          selectedDifficulty = "EASY";
          selectedCategory   = "Solar System";
        });
        _loadLeaderboard();
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: isSelected ? color : Colors.white,
        foregroundColor: Colors.white,
        elevation: isSelected ? 8 : 0,
        shadowColor: color.withValues(alpha: 0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
          side: BorderSide(
            color: isSelected ? color : Colors.grey.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          fontSize: 14,
          color: isSelected ? Colors.white : Colors.grey[700],
        ),
      ),
    );
  }

  Widget _buildFilterDropdowns() {
    final color = _getCurrentGameColor();

    if (selectedGame == "whiz_challenge" || selectedGame == "whiz_battle") {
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
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _buildDropdown(
            value: selectedCategory,
            items: ["Solar System","Scientists","The Human Body","Animals","Geometry","Starbooks"],
            onChanged: (v) {
              if (v != null) {
                setState(() => selectedCategory = v);
                _loadLeaderboard();
              }
            },
            color: color,
            width: 160,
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
    double width = 120,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 2),
      ),
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        isDense: true,
        underline: const SizedBox(),
        icon: const Icon(Icons.keyboard_arrow_down, size: 16, color: Colors.black),
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(12),
        items: items.asMap().entries.map((e) {
          final label = labels != null ? labels[e.key] : e.value;
          return DropdownMenuItem(
            value: e.value,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, fontFamily: 'Poppins', color: Colors.black),
            ),
          );
        }).toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildTableHeader() {
    final color = _getCurrentGameColor();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.8)]),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 50,
            child: Text("RANK", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          const SizedBox(width: 16),
          const Expanded(
            flex: 3,
            child: Text("PLAYER", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
          if (selectedGame == "whiz_challenge" || selectedGame == "whiz_battle") ...[
            const Expanded(
              child: Center(
                child: Text(
                  "TOTAL\nBADGES",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, height: 1.2),
                ),
              ),
            ),
            const Expanded(
              child: Center(child: Text("EASY",      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
            ),
            const Expanded(
              child: Center(child: Text("AVERAGE",   style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
            ),
            const Expanded(
              child: Center(child: Text("DIFFICULT", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
            ),
          ] else ...[
            const Expanded(
              child: Center(child: Text("FASTEST TIME", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
            ),
            const SizedBox(
              width: 80,
              child: Center(child: Text("MOVES", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12))),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRankingRow(Map<String, dynamic> player, int rank, bool isCurrentUser) {
    final cardColor   = isCurrentUser
        ? const Color(0xFFFDD000).withValues(alpha: 0.2)
        : (rank % 2 == 0 ? Colors.grey.withValues(alpha: 0.05) : Colors.white);
    final borderColor = isCurrentUser ? const Color(0xFFFDD000) : Colors.transparent;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: isCurrentUser ? 3 : 0),
        boxShadow: isCurrentUser
            ? [BoxShadow(color: const Color(0xFFFDD000).withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))]
            : null,
      ),
      child: Row(
        children: [
          SizedBox(width: 50, child: _buildRankBadge(rank)),
          const SizedBox(width: 16),
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _getRankColor(rank), width: 3),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      player['avatar'] ?? "assets/images-avatars/Adventurer.png",
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.person, color: Color(0xFF046EB8)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player['username'] ?? player['player_username'] ?? 'Unknown',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF046EB8)),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isCurrentUser)
                        const Text("YOU", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFFDD000))),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Stat columns
          if (selectedGame == "whiz_challenge" || selectedGame == "whiz_battle") ...[
            Expanded(child: _buildStatCell(
              "${(player['easy_count'] ?? 0) + (player['average_count'] ?? 0) + (player['difficult_count'] ?? 0)}",
              const Color(0xFF046EB8), bold: true,
            )),
            Expanded(child: _buildStatCell("${player['easy_count']      ?? 0}", const Color(0xFF1D9358))),
            Expanded(child: _buildStatCell("${player['average_count']   ?? 0}", const Color(0xFF046EB8))),
            Expanded(child: _buildStatCell("${player['difficult_count'] ?? 0}", const Color(0xFFBD442E))),
          ] else ...[
            Expanded(child: _buildStatCell(_formatTime(player['time_seconds']), const Color(0xFF046EB8))),
            SizedBox(width: 80, child: _buildStatCell("${player['moves'] ?? 0}", const Color(0xFF046EB8))),
          ],
        ],
      ),
    );
  }

  // ─── User Stats Panel (right side) ───────────────────────────────────────────

  Widget _buildUserStatsPanel() {
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 20, 20, 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.95), Colors.white.withValues(alpha: 0.85)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFDD000).withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildCompactUserProfile(),
          const SizedBox(height: 20),
          _buildBadgesSection(),
          const SizedBox(height: 16),
          Expanded(child: _buildGameStatsGrid()),
        ],
      ),
    );
  }

  Widget _buildCompactUserProfile() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF4A90BE),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: const Color(0xFFFDD000), width: 3),
            ),
            child: ClipOval(
              child: Image.asset(
                widget.userAvatar,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                const Icon(Icons.person, size: 30, color: Color(0xFFFDD000)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.username,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.star, color: Color(0xFFFDD000), size: 14),
                    const SizedBox(width: 4),
                    Text(
                      '$_playerStars',
                      style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgesSection() {
    const color = Color(0xFFFDD000);
    final currentDifficulty = _badgeDifficulties[_currentBadgeDifficultyIndex];
    final badgeCount = _getBadgeCount();

    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 3),
      ),
      child: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              color: color,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(9),
                topRight: Radius.circular(9),
              ),
            ),
            child: const Text(
              'Whiz Challenge',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Badges', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 80,
                    child: Row(
                      children: [
                        // Left arrow
                        IconButton(
                          icon: const Icon(Icons.chevron_left, size: 32),
                          color: color,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () {
                            final next = _currentBadgeDifficultyIndex > 0
                                ? _currentBadgeDifficultyIndex - 1
                                : _badgeDifficulties.length - 1;
                            _badgePageController.animateToPage(
                              next,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          },
                        ),

                        // Page view of badge icons
                        Expanded(
                          child: PageView.builder(
                            controller: _badgePageController,
                            onPageChanged: (i) => setState(() => _currentBadgeDifficultyIndex = i),
                            itemCount: _badgeDifficulties.length,
                            itemBuilder: (context, _) {
                              if (badgeCount == 0) {
                                return Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(3, (_) => Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Container(
                                      width: 60, height: 60,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.grey.withValues(alpha: 0.3), width: 2),
                                        color: Colors.grey.withValues(alpha: 0.1),
                                      ),
                                      child: const Icon(Icons.lock, color: Colors.grey, size: 30),
                                    ),
                                  )),
                                );
                              }
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(badgeCount, (badgeIndex) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Container(
                                      width: 60, height: 60,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: color, width: 4),
                                        color: Colors.white,
                                      ),
                                      child: ClipOval(
                                        child: Image.asset(
                                          _getBadgeImagePath(badgeIndex),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.emoji_events, color: color, size: 30),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              );
                            },
                          ),
                        ),

                        // Right arrow
                        IconButton(
                          icon: const Icon(Icons.chevron_right, size: 32),
                          color: color,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () {
                            final next = _currentBadgeDifficultyIndex < _badgeDifficulties.length - 1
                                ? _currentBadgeDifficultyIndex + 1
                                : 0;
                            _badgePageController.animateToPage(
                              next,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(currentDifficulty,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Colors.black)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameStatsGrid() {
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(child: _buildMemoryMatchCard()),
              const SizedBox(width: 10),
              Expanded(child: _buildPuzzleCard()),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(child: _buildBattleCard()),
      ],
    );
  }

  /// Memory Match personal fastest time card — fetches live from API.
  Widget _buildMemoryMatchCard() {
    const color = Color(0xFF656BE6);
    final difficulty = _gameDifficultiesDisplay[_currentMemoryDifficultyIndex];
    final timeStr    = _formatTime(_memoryMatchStats?['time_seconds']);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 3),
      ),
      child: Column(
        children: [
          _cardHeader('Whiz Memory Match', color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Fastest Time',
                      style: TextStyle(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text(timeStr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentMemoryDifficultyIndex =
                                (_currentMemoryDifficultyIndex - 1 + _gameDifficulties.length) % _gameDifficulties.length;
                            _memoryMatchStats = null;
                          });
                          _fetchMemoryMatchStat();
                        },
                      ),
                      Text(difficulty, style: const TextStyle(fontSize: 14, color: Colors.black)),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentMemoryDifficultyIndex =
                                (_currentMemoryDifficultyIndex + 1) % _gameDifficulties.length;
                            _memoryMatchStats = null;
                          });
                          _fetchMemoryMatchStat();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Puzzle personal fastest time card — fetches live from API.
  Widget _buildPuzzleCard() {
    const color = Color(0xFFE6833A);
    final category   = _puzzleCategories[_currentPuzzleCategoryIndex];
    final difficulty = _gameDifficultiesDisplay[_currentPuzzleDifficultyIndex];
    final timeStr    = _formatTime(_puzzleStats?['time_seconds']);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 3),
      ),
      child: Column(
        children: [
          _cardHeader('Whiz Puzzle', color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Fastest Time',
                      style: TextStyle(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text(timeStr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 8),

                  // Category navigator
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentPuzzleCategoryIndex =
                                (_currentPuzzleCategoryIndex - 1 + _puzzleCategories.length) % _puzzleCategories.length;
                            _puzzleStats = null;
                          });
                          _fetchPuzzleStat();
                        },
                      ),
                      Expanded(
                        child: Text(category,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: Colors.black)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentPuzzleCategoryIndex =
                                (_currentPuzzleCategoryIndex + 1) % _puzzleCategories.length;
                            _puzzleStats = null;
                          });
                          _fetchPuzzleStat();
                        },
                      ),
                    ],
                  ),

                  // Difficulty navigator
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentPuzzleDifficultyIndex =
                                (_currentPuzzleDifficultyIndex - 1 + _gameDifficulties.length) % _gameDifficulties.length;
                            _puzzleStats = null;
                          });
                          _fetchPuzzleStat();
                        },
                      ),
                      Text(difficulty, style: const TextStyle(fontSize: 13, color: Colors.black)),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: color, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          setState(() {
                            _currentPuzzleDifficultyIndex =
                                (_currentPuzzleDifficultyIndex + 1) % _gameDifficulties.length;
                            _puzzleStats = null;
                          });
                          _fetchPuzzleStat();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBattleCard() {
    const color = Color(0xFFC571E2);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 3),
      ),
      child: Column(
        children: [
          _cardHeader('Whiz Battle', color),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_battleGoldMedals == 0) ...[
                    Container(
                      width: 60, height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey.withValues(alpha: 0.3), width: 2),
                        color: Colors.grey.withValues(alpha: 0.1),
                      ),
                      child: const Icon(Icons.lock, color: Colors.grey, size: 30),
                    ),
                    const SizedBox(height: 8),
                    const Text('No medals yet', style: TextStyle(fontSize: 13, color: Colors.grey)),
                  ] else ...[
                    const Icon(Icons.emoji_events, color: Color(0xFFFFD700), size: 48),
                    const SizedBox(height: 8),
                    Text(
                      '$_battleGoldMedals',
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFFFFD700)),
                    ),
                    Text(
                      _battleGoldMedals == 1 ? 'Gold Medal' : 'Gold Medals',
                      style: const TextStyle(fontSize: 13, color: Colors.black),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Shared small helpers ─────────────────────────────────────────────────────

  Widget _cardHeader(String title, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(9),
          topRight: Radius.circular(9),
        ),
      ),
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
      ),
    );
  }

  Widget _buildStatCell(String value, Color color, {bool bold = false}) {
    return Center(
      child: Text(
        value,
        style: TextStyle(
          fontSize: bold ? 18 : 16,
          fontWeight: bold ? FontWeight.bold : FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildRankBadge(int rank) {
    final bgColor   = _getRankColor(rank);
    final medalIcon = rank <= 3 ? Icons.emoji_events : null;

    return Container(
      width: 45, height: 45,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: bgColor.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Center(
        child: medalIcon != null
            ? Icon(medalIcon, color: Colors.white, size: 24)
            : Text("$rank", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
      ),
    );
  }

  Color _getRankColor(int rank) {
    switch (rank) {
      case 1:  return const Color(0xFFFFD700);
      case 2:  return const Color(0xFFC0C0C0);
      case 3:  return const Color(0xFFCD7F32);
      default: return const Color(0xFF046EB8);
    }
  }
}