// Mirrors the frozen `Team` contract in
// Feedback_Board/packages/shared/types.ts.

class Team {
  final String id;
  final String name;
  final DateTime createdAt;

  Team({required this.id, required this.name, required this.createdAt});

  factory Team.fromJson(Map<String, dynamic> json) => Team(
        id: json['id'] as String,
        name: json['name'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}
