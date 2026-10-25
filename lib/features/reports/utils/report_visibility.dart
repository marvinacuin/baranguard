bool isReportRemoved(Map<String, dynamic> data) {
  return data["isRemoved"] == true;
}

bool isOperationalReport(Map<String, dynamic> data) {
  return !isReportRemoved(data);
}
