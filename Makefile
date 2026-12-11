SWIFT_FLAGS ?= --disable-sandbox

.PHONY: app run icon test vendor clean

app:
	scripts/bundle.sh $(SWIFT_FLAGS)

icon: # only the icon, for a quick look: build/icon/
	scripts/icon.sh build/icon

vendor:
	scripts/vendor.sh

run: app
	pluginkit -a build/Folio.app/Contents/PlugIns/FolioQuickLook.appex || echo "warning: pluginkit -a failed" >&2
	qlmanage -r >/dev/null || echo "warning: qlmanage -r failed" >&2
	open build/Folio.app

test: vendor # the render template test loads web/vendor/
	scripts/test.sh $(SWIFT_FLAGS)

clean:
	rm -rf .build build
