# ACH Node SDK

Generated TypeScript SDK for the [moov-io/ach](https://github.com/moov-io/ach) HTTP API.

This package is an HTTP client. Every create, parse, or validate call needs a running moov-io/ach server. The SDK does not build or parse NACHA files in-process.

## Prerequisites

- Node.js 18 or later
- A running [moov-io/ach](https://github.com/moov-io/ach) server. The HTTP API listens on port 8080. Admin and metrics listen on port 9090.

Start the server with Docker:

```bash
docker run -p 8080:8080 -p 9090:9090 moov/ach:v1.72.2
```

Or install and run the Go binary:

```bash
go install github.com/moov-io/ach/cmd/server@v1.72.2
server
```

The default client base path is `http://localhost:8080`. See the [moov-io/ach README](https://github.com/moov-io/ach) for other ways to run the server.

## Installation

The npm `latest` tag is still 1.12.0 (published August 2024). 1.12.0 does not contain the current client code. The 1.12.0 package bundles the openapi-generator jar. It does not have these methods:

- `mergeFiles`
- `reverseFile`
- `createNewFile`
- `balanceFile`
- `createFileWithGeneratedID`

The PPD example in this README does not compile with 1.12.0. In 1.12.0, `EntryDetailTransactionCodeEnum` does not exist. In 1.12.0, `CreateFile` must have `IATBatches`. GitHub's latest release is v1.14.0. This repository is at 2.0.0. npm does not have 2.0.0.

Until npm has 2.0.0, build a tarball from this repository. Then install the tarball in your project. First, build the tarball in a clone of this repository:

```bash
git clone https://github.com/moov-io/ach-node-sdk.git
cd ach-node-sdk
npm ci
npm pack
```

`npm pack` compiles TypeScript into `dist/` before it writes `ach-node-sdk-2.0.0.tgz`.

Then, from your own project directory, install the tarball:

```bash
cd /path/to/your-project
npm install /path/to/ach-node-sdk/ach-node-sdk-2.0.0.tgz
```

Do not run `npm install ./ach-node-sdk-2.0.0.tgz` inside the cloned repository. That command installs the SDK into itself. It also changes `package.json` and `package-lock.json` in the clone.

`npm install ach-node-sdk` installs 1.12.0 from npm. Do not use this command until 2.0.0 is published.

## Usage

CommonJS (`require` in a `.js` file):

```js
const { ACHFilesApi, Configuration } = require('ach-node-sdk');
```

ES modules or TypeScript (`import` in a `.mjs` file, a project with `"type": "module"`, or TypeScript):

```js
import { ACHFilesApi, Configuration } from 'ach-node-sdk';
```

A plain `.js` CommonJS project cannot use `import` unless you set `"type": "module"` or rename the file to `.mjs`.

Build the client. The default base path is `http://localhost:8080` when you omit `basePath`.

```js
const configuration = new Configuration({ basePath: 'http://localhost:8080' });
const achFilesApi = new ACHFilesApi(configuration);
```

List files on the server:

```js
achFilesApi.getFiles().then(({ data }) => {
  console.log(data);
  // { files: [], error: null }
});
```

`createFile` and `createNewFile` take `body` as a `string`. The client sends that string as `text/plain`. The server accepts either NACHA text or JSON (use `JSON.stringify` on a `CreateFile` object). Amounts are integer cents. On a failed request, the server error message is at `error.response.data.error`.

The examples below are TypeScript. You can run them with [tsx](https://www.npmjs.com/package/tsx): `npx tsx example.ts`. You can also compile them with `tsc`. Then run the JavaScript output with Node.js. Node.js 22.18 and later, and Node.js 23.6 and later, can also run a `.ts` file directly. This works when `package.json` has `"type": "module"` or no `type` field. It does not work when `package.json` has `"type": "commonjs"`. Before you compile with `tsc`, install the Node.js type definitions: `npm install --save-dev @types/node`.

### Build a PPD credit file

```ts
import {
  ACHFilesApi,
  Configuration,
  EntryDetailTransactionCodeEnum,
} from 'ach-node-sdk';
import type { CreateFile, ModelError } from 'ach-node-sdk';

const achFilesApi = new ACHFilesApi(
  new Configuration({ basePath: 'http://localhost:8080' })
);

const file: CreateFile = {
  fileHeader: {
    immediateOrigin: '121042882',
    immediateOriginName: 'My Company',
    immediateDestination: '231380104',
    immediateDestinationName: 'Receiving Bank',
    // Format YYMMDD. This field is optional in the TypeScript type.
    // The server sets the current date when both date and time are empty.
    fileCreationDate: '261126',
  },
  batches: [
    {
      batchHeader: {
        serviceClassCode: 220, // credits only
        companyName: 'MY COMPANY',
        companyIdentification: '121042882',
        standardEntryClassCode: 'PPD',
        companyEntryDescription: 'PAYROLL',
        effectiveEntryDate: '261127',
        ODFIIdentification: '12104288',
      },
      entryDetails: [
        {
          transactionCode: EntryDetailTransactionCodeEnum.NUMBER_22, // checking credit
          RDFIIdentification: '23138010',
          checkDigit: '4',
          DFIAccountNumber: '123456789',
          amount: 10000, // $100.00 in cents
          individualName: 'JANE DOE',
        },
      ],
    },
  ],
  // IATBatches is optional in the generated CreateFile type.
};

async function buildPayrollFile() {
  try {
    const created = await achFilesApi.createFile('payroll-001', JSON.stringify(file));
    console.log(created.data.id);

    const validated = await achFilesApi.validateFile('payroll-001');
    // The response body is a ModelError object with an `error` message.
    const validation = validated.data as unknown as ModelError;
    if (validation.error) {
      throw new Error(validation.error);
    }

    const contents = await achFilesApi.getFileContents('payroll-001');
    console.log(contents.data); // NACHA text, 94-character records
  } catch (err) {
    const e = err as { response?: { data?: { error?: string } }; message?: string };
    console.error(e.response?.data?.error ?? e.message);
    process.exitCode = 1;
  }
}

buildPayrollFile();
```

### Parse an `.ach` file

```ts
import * as fs from 'fs';
import { ACHFilesApi, Configuration } from 'ach-node-sdk';
import type { ModelError } from 'ach-node-sdk';

const achFilesApi = new ACHFilesApi(
  new Configuration({ basePath: 'http://localhost:8080' })
);

async function parseAchFile() {
  try {
    // Use a NACHA file, for example ppd-debit.ach from
    // https://github.com/moov-io/ach/tree/master/test/testdata
    const nacha = fs.readFileSync('./ppd-debit.ach', 'utf8');
    const created = await achFilesApi.createFile('upload-001', nacha);
    console.log(created.data.id);

    const validated = await achFilesApi.validateFile('upload-001');
    // The response body is a ModelError object with an `error` message.
    const validation = validated.data as unknown as ModelError;
    if (validation.error) {
      throw new Error(validation.error);
    }

    const contents = await achFilesApi.getFileContents('upload-001');
    console.log(contents.data);
  } catch (err) {
    const e = err as { response?: { data?: { error?: string } }; message?: string };
    console.error(e.response?.data?.error ?? e.message);
    process.exitCode = 1;
  }
}

parseAchFile();
```

### Merge, reverse, and flatten files

`mergeFiles` and `reverseFile` are not in npm 1.12.0. Use the tarball install from this repository for these two methods. `flattenFile` is also in npm 1.12.0. You can use npm 1.12.0 or the tarball for `flattenFile`.

`mergeFiles` merges the files with the given IDs into one or more files. The files `payroll-001` and `payroll-002` must be on the server. The PPD example creates `payroll-001`. Create `payroll-002` in the same way before you run this example. The response contains the merged files:

```ts
import { ACHFilesApi, Configuration } from 'ach-node-sdk';

const achFilesApi = new ACHFilesApi(
  new Configuration({ basePath: 'http://localhost:8080' })
);

async function mergeFiles() {
  try {
    const merged = await achFilesApi.mergeFiles({ fileIDs: ['payroll-001', 'payroll-002'] });
    for (const file of merged.data.files ?? []) {
      console.log(file.id);
    }
  } catch (err) {
    const e = err as { response?: { data?: { error?: string } }; message?: string };
    console.error(e.response?.data?.error ?? e.message);
    process.exitCode = 1;
  }
}

mergeFiles();
```

`reverseFile` creates a new file that reverses each entry of the given file. The file must be on the server. The response contains the ID of the new file:

```ts
import { ACHFilesApi, Configuration } from 'ach-node-sdk';

const achFilesApi = new ACHFilesApi(
  new Configuration({ basePath: 'http://localhost:8080' })
);

async function reverseFile() {
  try {
    const reversed = await achFilesApi.reverseFile('payroll-001');
    console.log(reversed.data.id);
  } catch (err) {
    const e = err as { response?: { data?: { error?: string } }; message?: string };
    console.error(e.response?.data?.error ?? e.message);
    process.exitCode = 1;
  }
}

reverseFile();
```

`flattenFile` consolidates the batches and entries of a file into the minimum number of batches. The file must be on the server. The response contains the ID of the flattened file:

```ts
import { ACHFilesApi, Configuration } from 'ach-node-sdk';

const achFilesApi = new ACHFilesApi(
  new Configuration({ basePath: 'http://localhost:8080' })
);

async function flattenFile() {
  try {
    const flattened = await achFilesApi.flattenFile('payroll-001');
    console.log(flattened.data.id);
  } catch (err) {
    const e = err as { response?: { data?: { error?: string } }; message?: string };
    console.error(e.response?.data?.error ?? e.message);
    process.exitCode = 1;
  }
}

flattenFile();
```

See the [generated documentation](https://moov-io.github.io/ach-node-sdk/docs/) for more detail.

## Building Locally

This project needs Node.js 18 or later. Install the dependencies, then compile the TypeScript sources into `dist/`:

```bash
npm ci
npm run build
```

`npm ci` installs the pinned devDependencies, including TypeScript. Use `npx tsc --build tsconfig.json` if you need to invoke the compiler directly.

## Generating Client

`make client` regenerates the TypeScript client from a moov-io/ach OpenAPI document. It requires `make`, Java, Maven, curl, and a `python` command on `PATH`. The `openapi-generator` script stops if it cannot find `mvn`, `python`, or `curl`. A system that has only `python3` does not have a `python` command.

The committed client was generated from [moov-io/ach master at `82c06daf`](https://github.com/moov-io/ach/commit/82c06daf47ad6ff45253a9594c2557656283906f). The latest ach release is v1.72.2. Compared with ach v1.62.0, this client adds the `balanceFile` and `createFileWithGeneratedID` methods, the `preserveBatchNumbers` query parameter, the `originatorDateOfBirth` and `receiverDateOfBirth` fields, and the `CreateFileErrorResponse` and `DeleteFileResponse` types. `ACH_VERSION` can be a tag, a branch, or a commit. To regenerate the committed client:

```bash
make client ACH_VERSION=82c06daf47ad6ff45253a9594c2557656283906f
```

The default `ACH_VERSION` in the makefile is this commit. If you use an older ach tag, the generated client does not have the newer endpoints.

The `balanceFile` and `createFileWithGeneratedID` methods are new in this client. The moov-io/ach servers v1.69.1 and later already have the matching endpoints: `POST /files/{fileID}/balance`, and `POST /files/{fileID}` with the file ID `create`.

## Upgrade Notes

Version 2.0.0 is a major version. It contains changes that are not compatible with 1.x. This client is generated from moov-io/ach master `82c06daf`. Check your calls to the methods below before you upgrade from 1.x to 2.0.0. The positions in the tables below are compared with 1.14.0. In 1.12.0 and 1.13.0, `checkFile`, `createFile` and `validateFile` have fewer arguments, and the flags are in a different order. If you use 1.12.0 or 1.13.0, count the arguments of each positional call again.

The breaking changes in 2.0.0 are:

- `segmentFile`: the first argument is now the ACH file, not the request ID.
- `preserveBatchNumbers`: this new argument moves each later positional argument of `checkFile`, `createFile`, `createNewFile` and `validateFile` one place to the right. The later arguments include `xRequestID`, `validateOpts` and the Axios `options` argument.
- `SegmentFile.file` is now required.
- `CreateFile.batches`, `CreateFile.IATBatches` and `FileHeader.fileCreationDate` are now optional.
- `deleteACHFile`: the return type is now `AxiosPromise<DeleteFileResponse>` instead of `AxiosPromise<void>`.

### segmentFile

Before: `segmentFile(xRequestID?, body?, options?)`

After: `segmentFile(body, xRequestID?, options?)`

The first argument is now the ACH file. If you pass two strings in the old order, the client sends the request ID as the body, and it sends the ACH file in the `X-Request-ID` header. TypeScript does not report this error when both arguments are strings.

```ts
// Before
await api.segmentFile('request-001', nacha);

// After
await api.segmentFile(nacha, 'request-001');
```

### preserveBatchNumbers

`checkFile`, `createFile`, `createNewFile` and `validateFile` have a new optional `preserveBatchNumbers` argument. It is directly before `preserveSpaces`. Each later positional argument moves one place to the right.

| Method | Position of `preserveBatchNumbers` in 2.0.0 | Position of `preserveSpaces` in 1.14.0 | Position of `preserveSpaces` in 2.0.0 |
|:--|:--|:--|:--|
| `checkFile` | 19 | 19 | 20 |
| `validateFile` | 19 | 19 | 20 |
| `createFile` | 21 | 21 | 22 |
| `createNewFile` | 21 | 21 | 22 |

All these arguments are optional booleans. TypeScript does not report an error when an old positional call sends a flag to a different query parameter. If you pass these flags by position, add `undefined` at position 19 (`checkFile` and `validateFile`) or position 21 (`createFile` and `createNewFile`) of the old call. The later arguments of the call then move one place to the right, to their new positions. If you do not pass the later flags by position, no change is necessary.

### Request ID and Axios options

The new `preserveBatchNumbers` argument also moves `xRequestID`, `validateOpts` and the Axios `options` argument of `checkFile`, `createFile`, `createNewFile` and `validateFile` one place to the right.

| Method | Argument | Position in 1.14.0 | Position in 2.0.0 |
|:--|:--|:--|:--|
| `checkFile` | `xRequestID` | 26 | 27 |
| `checkFile` | `options` | 27 | 28 |
| `createFile` | `options` | 28 | 29 |
| `createNewFile` | `options` | 28 | 29 |
| `validateFile` | `xRequestID` | 26 | 27 |
| `validateFile` | `validateOpts` | 27 | 28 |
| `validateFile` | `options` | 28 | 29 |

In `createFile` and `createNewFile`, `xRequestID` is argument 3. This position does not change.

A JavaScript call that passes the Axios `options` object by position in the old last position now sends that object as a different argument:

- `checkFile`: the object becomes `xRequestID`. The client sends `[object Object]` in the `X-Request-ID` header.
- `createFile` and `createNewFile`: the object becomes `unorderedBatchNumbers`. The client puts the properties of the object in the query parameters, for example `unorderedBatchNumbers.timeout=5000`.
  If the object contains credentials, for example an `Authorization` header or an `auth` object, the client puts these credentials in the request URL. Server logs, proxies and other systems that record URLs can then contain these credentials.
- `validateFile`: the object becomes `validateOpts`. The client can put the object in the request body of `POST /files/{fileID}/validate`.

In all these cases, the per-call Axios settings, for example headers and timeout, are not used. TypeScript reports an error for `checkFile`, `createFile` and `createNewFile`, because the object is in a position that expects a string or a boolean. For `validateFile`, TypeScript reports an error when the object has no property in common with `ValidateOpts`, for example an object with only `timeout`. TypeScript does not report an error when the object has the type `any`.

To correct a 1.14.0 call that passes these arguments by position, add `undefined` one time at the position of `preserveBatchNumbers`: position 19 for `checkFile` and `validateFile`, and position 21 for `createFile` and `createNewFile`. Each later argument of the call, including the Axios `options` object, then moves one place to the right, to its new position.

### deleteACHFile

`deleteACHFile` now returns `AxiosPromise<DeleteFileResponse>` instead of `AxiosPromise<void>`. If your code gives the result the type `AxiosPromise<void>`, update that type.

## Generating Docs

```bash
npm ci
npm run docs
```

This runs the pinned `typedoc` devDependency through `npx` (see the `docs` script and the makefile).
