class UserModel {
  final String id;
  final String fullName;
  final String address;
  final String contactNumber;
  final String birthDate;
  final int age;
  final String email;
  final String role;
  final bool isVerified;

  const UserModel({
    required this.id,
    required this.fullName,
    required this.address,
    required this.contactNumber,
    required this.birthDate,
    required this.age,
    required this.email,
    this.role = "Citizen",
    this.isVerified = false,
  });

  Map<String, dynamic> toMap() {
    return {
      "uid": id,
      "fullName": fullName,
      "address": address,
      "contactNumber": contactNumber,
      "birthDate": birthDate,
      "age": age,
      "email": email,
      "role": role,
      "isVerified": isVerified,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map["uid"] ?? "",
      fullName: map["fullName"] ?? "",
      address: map["address"] ?? "",
      contactNumber: map["contactNumber"] ?? "",
      birthDate: map["birthDate"] ?? "",
      age: map["age"] ?? 0,
      email: map["email"] ?? "",
      role: map["role"] ?? "Citizen",
      isVerified: map["isVerified"] ?? false,
    );
  }
}