class ReportModel {
  final String reportId;
  final String userId;

  final String category;
  final String description;
  final String purokSubdivision;

  final String imageUrl;

  final double latitude;
  final double longitude;

  final String status;
  final bool isRemoved;

  final DateTime createdAt;
  final DateTime updatedAt;

  ReportModel({
    required this.reportId,
    required this.userId,
    required this.category,
    required this.description,
    required this.purokSubdivision,
    required this.imageUrl,
    required this.latitude,
    required this.longitude,
    required this.status,
    this.isRemoved = false,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      "reportId": reportId,
      "userId": userId,
      "category": category,
      "description": description,
      "purokSubdivision": purokSubdivision,
      "imageUrl": imageUrl,
      "latitude": latitude,
      "longitude": longitude,
      "status": status,
      "isRemoved": isRemoved,
      "createdAt": createdAt,
      "updatedAt": updatedAt,
    };
  }

  factory ReportModel.fromMap(Map<String, dynamic> map) {
    return ReportModel(
      reportId: map["reportId"],
      userId: map["userId"],
      category: map["category"],
      description: map["description"],
      purokSubdivision: map["purokSubdivision"]?.toString() ?? "Not specified",
      imageUrl: map["imageUrl"],
      latitude: map["latitude"],
      longitude: map["longitude"],
      status: map["status"],
      isRemoved: map["isRemoved"] == true,
      createdAt: map["createdAt"].toDate(),
      updatedAt: (map["updatedAt"] ?? map["createdAt"]).toDate(),
    );
  }
}
