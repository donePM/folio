SWIFT_FLAGS ?= --disable-sandbox

.PHONY: app run test vendor clean

app:
	scripts/bundle.sh $(SWIFT_FLAGS)

vendor:
	scripts/vendor.sh

run: app
	open build/Folio.app

test: vendor # the render template test loads web/vendor/
	scripts/test.sh $(SWIFT_FLAGS)

clean:
	rm -rf .build build
