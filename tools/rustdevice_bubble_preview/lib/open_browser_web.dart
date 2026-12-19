// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

void openPreviewInNewTab(String url) {
  html.window.open(url, '_blank');
}

void setPreviewTitleImpl(String title) {
  html.document.title = title;
}
