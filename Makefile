.PHONY: deps verify-deps build test icon app install signing-identity clean

APP_NAME = MarkdownViewer
VENDOR_DIR = Sources/MarkdownViewerLib/Resources/vendor

# SwiftUI in SDK 27+ implements @State as a macro from the SwiftUIMacros plugin,
# which ships only with full Xcode. With CommandLineTools alone, build against
# the newest SDK that still declares @State as a property wrapper.
ifeq ($(wildcard /Applications/Xcode*.app),)
  SWIFT_SDK ?= $(shell xcrun --sdk macosx26.5 --show-sdk-path 2>/dev/null)
endif
SWIFT_SDK_FLAG = $(if $(SWIFT_SDK),--sdk "$(SWIFT_SDK)")

# Code signing. Ad-hoc signing ("-") embeds no certificate, so the app's
# designated requirement degrades to the binary CDHash. The CDHash changes on
# every build, which makes LaunchServices and TCC treat each rebuild as a
# different app: File > Open Recent is reset and privacy grants are lost.
# Signing with any certificate gives a stable requirement instead, so prefer
# the local development identity created by `make signing-identity`.
CODESIGN_IDENTITY ?= $(shell security find-identity -p codesigning -v 2>/dev/null | \
	sed -n 's/.*"\(MarkdownViewer Dev\)".*/\1/p' | head -1)
CODESIGN_SIGN = $(if $(CODESIGN_IDENTITY),$(CODESIGN_IDENTITY),-)

# Pinned versions
MARKED_VERSION = 15.0.8
MERMAID_VERSION = 11.13.0
DOMPURIFY_VERSION = 3.2.4
GH_MARKDOWN_CSS_VERSION = 5.8.1
HLJS_VERSION = 11.11.1
FA_VERSION = 6.7.2
JSYAML_VERSION = 5.6.2

deps:
	@mkdir -p $(VENDOR_DIR)
	@echo "Downloading marked.js@$(MARKED_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/npm/marked@$(MARKED_VERSION)/marked.min.js" -o $(VENDOR_DIR)/marked.min.js
	@echo "Downloading mermaid.js@$(MERMAID_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/npm/mermaid@$(MERMAID_VERSION)/dist/mermaid.min.js" -o $(VENDOR_DIR)/mermaid.min.js
	@echo "Downloading DOMPurify@$(DOMPURIFY_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/npm/dompurify@$(DOMPURIFY_VERSION)/dist/purify.min.js" -o $(VENDOR_DIR)/purify.min.js
	@echo "Downloading js-yaml@$(JSYAML_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/npm/js-yaml@$(JSYAML_VERSION)/dist/browser/js-yaml.umd.min.js" -o $(VENDOR_DIR)/js-yaml.min.js
	@echo "Downloading github-markdown-css@$(GH_MARKDOWN_CSS_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/npm/github-markdown-css@$(GH_MARKDOWN_CSS_VERSION)/github-markdown.css" -o $(VENDOR_DIR)/github-markdown.css
	@echo "Downloading highlight.js@$(HLJS_VERSION)..."
	@curl -sL "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release@$(HLJS_VERSION)/build/highlight.min.js" -o $(VENDOR_DIR)/highlight.min.js
	@curl -sL "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release@$(HLJS_VERSION)/build/styles/github.min.css" -o $(VENDOR_DIR)/hljs-github.min.css
	@curl -sL "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release@$(HLJS_VERSION)/build/styles/github-dark.min.css" -o $(VENDOR_DIR)/hljs-github-dark.min.css
	@echo "Downloading Font Awesome@$(FA_VERSION)..."
	@curl -sL "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/$(FA_VERSION)/css/all.min.css" -o $(VENDOR_DIR)/fontawesome-raw.css
	@curl -sL "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/$(FA_VERSION)/webfonts/fa-solid-900.woff2" -o $(VENDOR_DIR)/fa-solid-900.woff2
	@curl -sL "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/$(FA_VERSION)/webfonts/fa-regular-400.woff2" -o $(VENDOR_DIR)/fa-regular-400.woff2
	@curl -sL "https://cdnjs.cloudflare.com/ajax/libs/font-awesome/$(FA_VERSION)/webfonts/fa-brands-400.woff2" -o $(VENDOR_DIR)/fa-brands-400.woff2
	@echo "Inlining Font Awesome fonts..."
	@cd $(VENDOR_DIR) && \
		SOLID=$$(base64 -i fa-solid-900.woff2) && \
		REGULAR=$$(base64 -i fa-regular-400.woff2) && \
		BRANDS=$$(base64 -i fa-brands-400.woff2) && \
		sed \
			-e "s|../webfonts/fa-solid-900.woff2|data:font/woff2;base64,$$SOLID|g" \
			-e "s|../webfonts/fa-regular-400.woff2|data:font/woff2;base64,$$REGULAR|g" \
			-e "s|../webfonts/fa-brands-400.woff2|data:font/woff2;base64,$$BRANDS|g" \
			fontawesome-raw.css > fontawesome.css && \
		rm -f fontawesome-raw.css fa-solid-900.woff2 fa-regular-400.woff2 fa-brands-400.woff2
	@echo "Done."

verify-deps:
	@echo "Verifying vendor dependency checksums..."
	@cd $(VENDOR_DIR) && shasum -a 256 -c ../../../../vendor-checksums.sha256
	@echo "All checksums verified."

build: deps
	swift build -c release $(SWIFT_SDK_FLAG)

test:
	swift test $(SWIFT_SDK_FLAG)

icon:
	swift scripts/generate-icon.swift

signing-identity:
	@chmod +x scripts/create-signing-identity.sh
	@scripts/create-signing-identity.sh

app: build icon
	@rm -rf $(APP_NAME).app
	@mkdir -p $(APP_NAME).app/Contents/MacOS
	@mkdir -p $(APP_NAME).app/Contents/Resources
	@BIN_PATH=$$(swift build -c release $(SWIFT_SDK_FLAG) --show-bin-path) && \
		cp "$$BIN_PATH/$(APP_NAME)" $(APP_NAME).app/Contents/MacOS/ && \
		cp -r "$$BIN_PATH/MarkdownViewer_MarkdownViewerLib.bundle" $(APP_NAME).app/Contents/Resources/ 2>/dev/null || true
	@cp Info.plist $(APP_NAME).app/Contents/
	@cp AppIcon.icns $(APP_NAME).app/Contents/Resources/ 2>/dev/null || true
	@echo -n "APPL????" > $(APP_NAME).app/Contents/PkgInfo
	@codesign --force --sign "$(CODESIGN_SIGN)" $(APP_NAME).app
	@echo "Built $(APP_NAME).app (signed with: $(CODESIGN_SIGN))"

# Replace rather than merge the bundle: `cp -r` into an existing directory
# leaves stale files from the previous build behind.
install: app
	@rm -rf /Applications/$(APP_NAME).app
	@cp -r $(APP_NAME).app /Applications/
	@echo "Installed to /Applications/$(APP_NAME).app"
	@echo "To set as default for .md files:"
	@echo "  1. Right-click any .md file in Finder"
	@echo "  2. Get Info (Cmd+I)"
	@echo "  3. Open with -> Markdown Viewer -> Change All"

clean:
	swift package clean
	rm -rf $(APP_NAME).app
