# The committed TypeScript client was generated from moov-io/ach master at babc1f34.
# ACH_VERSION can be a tag, a branch, or a commit (for example v1.70.1 or master).
ACH_VERSION ?= babc1f34f15ba51bb2a7dc1612bc8e8b07329bba
OPENAPI_GENERATOR_VERSION ?= 6.6.0

.PHONY: build
build:
	npx tsc --build tsconfig.json

.PHONY: client
# Generating the client requires Java and Maven. The wrapper script uses Maven
# to download the OpenAPI Generator JAR for OPENAPI_GENERATOR_VERSION.
client:
	@chmod +x ./openapi-generator
	@rm -rf ./client
	OPENAPI_GENERATOR_VERSION=$(OPENAPI_GENERATOR_VERSION) ./openapi-generator generate -i https://raw.githubusercontent.com/moov-io/ach/$(ACH_VERSION)/openapi.yaml -g typescript-axios

.PHONY: docs
docs:
	npx typedoc --out docs/ *.ts
