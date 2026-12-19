import 'open_browser_stub.dart' if (dart.library.html) 'open_browser_web.dart';

void openPreviewInBrowser(String url) => openPreviewInNewTab(url);
void setPreviewTitle(String title) => setPreviewTitleImpl(title);
