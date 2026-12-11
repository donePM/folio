SWIFT_FLAGS ?= --disable-sandbox

.PHONY: app run test clean

app:
	scripts/bundle.sh $(SWIFT_FLAGS)

run: app
	open build/Folio.app

test:
	scripts/test.sh $(SWIFT_FLAGS)

clean:
	rm -rf .build build
