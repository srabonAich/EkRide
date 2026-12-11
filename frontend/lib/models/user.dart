class User {
  final int id;
  final String email;
  final String fullName;
  final String? phone;
  final String? university;
  final String? studentId;
  final String? gender;
  final String? bio;
  final String? emergencyContact;
  final String? profilePhotoUrl;
  final String role;
  final double rating;
  final bool emailVerified;
  final DateTime? createdAt;

  User({
    required this.id,
    required this.email,
    required this.fullName,
    this.phone,
    this.university,
    this.studentId,
    this.gender,
    this.bio,
    this.emergencyContact,
    this.profilePhotoUrl,
    required this.role,
    required this.rating,
    this.emailVerified = true,
    this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] is num) ? (json['id'] as num).toInt() : 0,
      email: json['email'] ?? '',
      fullName: json['fullName'] ?? '',
      phone: json['phone'],
      university: json['university'],
      studentId: json['studentId'],
      gender: json['gender'],
      bio: json['bio'],
      emergencyContact: json['emergencyContact'],
      profilePhotoUrl: json['profilePhotoUrl'],
      role: json['role'] ?? 'PASSENGER',
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 5.0,
      emailVerified: json['emailVerified'] is bool ? json['emailVerified'] as bool : true,
      createdAt: json['createdAt'] is String
          ? DateTime.tryParse(json['createdAt'])
          : null,
    );
  }
}
