

import '../models/user_model.dart';

class LeaderboardService {
  // Demo leaderboard data.
  final List<HumUser> _users = [];

  // Add or update a user in the leaderboard.
  void addOrUpdateUser(HumUser user) {
    final index = _users.indexWhere(
      (item) => item.id == user.id,
    );

    if (index == -1) {
      _users.add(user);
    } else {
      _users[index] = user;
    }
  }

  // Top users by level.
  List<HumUser> getTopUsers({int limit = 50}) {
    final sortedUsers = List<HumUser>.from(_users);

    sortedUsers.sort(
      (a, b) => b.level.compareTo(a.level),
    );

    return sortedUsers.take(limit).toList();
  }

  // Top streamers by followers.
  List<HumUser> getTopStreamers({int limit = 50}) {
    final streamers = _users
        .where((user) => user.isStreamer)
        .toList();

    streamers.sort(
      (a, b) => b.followers.compareTo(a.followers),
    );

    return streamers.take(limit).toList();
  }

  // Top users by received coins.
  List<HumUser> getTopEarners({int limit = 50}) {
    final sortedUsers = List<HumUser>.from(_users);

    sortedUsers.sort(
      (a, b) => b.coins.compareTo(a.coins),
    );

    return sortedUsers.take(limit).toList();
  }

  // Find a user's rank by level.
  int getUserRank(String userId) {
    final sortedUsers = getTopUsers(
      limit: _users.length,
    );

    final index = sortedUsers.indexWhere(
      (user) => user.id == userId,
    );

    return index == -1 ? 0 : index + 1;
  }

  // Search for a user.
  HumUser? findUser(String userId) {
    for (final user in _users) {
      if (user.id == userId) {
        return user;
      }
    }

    return null;
  }

  // Clear demo leaderboard.
  void clearLeaderboard() {
    _users.clear();
  }
}
