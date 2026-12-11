SWIFT_FLAGS ?= --disable-sandbox

.PHONY: app run test vendor clean

app:
	scripts/bundle.sh $(SWIFT_FLAGS)

vendor:
	scripts/vendor.sh

run: app
	open build/Folio.app

test:
	scripts/test.sh $(SWIFT_FLAGS)

clean:
	rm -rf .build build
