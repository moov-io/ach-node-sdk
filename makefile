# The committed TypeScript client was generated from moov-io/ach master at 82c06daf.
# ACH_VERSION can be a tag, a branch, or a commit (for example v1.70.1 or master).
ACH_VERSION ?= 82c06daf47ad6ff45253a9594c2557656283906f
OPENAPI_GENERATOR_VERSION ?= 6.6.0

.PHONY: build
build:
	npx tsc --build tsconfig.json

.PHONY: client
# Generating the client requires Java, Maven, curl, and a python command. The wrapper script uses Maven
# to download the OpenAPI Generator JAR for OPENAPI_GENERATOR_VERSION.
client:
	@chmod +x ./openapi-generator
	@rm -rf ./client
	OPENAPI_GENERATOR_VERSION=$(OPENAPI_GENERATOR_VERSION) ./openapi-generator generate -i https://raw.githubusercontent.com/moov-io/ach/$(ACH_VERSION)/openapi.yaml -g typescript-axios

.PHONY: docs
docs:
	npx typedoc --out docs/ *.ts
