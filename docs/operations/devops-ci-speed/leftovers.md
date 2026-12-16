# devops/ci-speed: leftovers

Items this work left on the laptop. Nothing listed here has been deleted. The maintainer decides what
happens to them.

## 16 December: three suites stopped while running

To repeat one case of `validator-hardening-iteration2` under load, three other suites ran beside it.
They were stopped as soon as the case ended, three times, so their own cleanup did not run. All items
are in the user's temp folder and were found by their creation time.

| Suite | Name pattern | 20:42:01 to 20:44:19 | 20:44:38 to 20:46:51 | 20:47:10 to 20:50:12 |
| --- | --- | --- | --- | --- |
| `message-identity` | folder `f202-msgid-<32 hex>` | 5 | 6 | 4 |
| `message-identity` | file `f202-msgid-preupdate-<32 hex>.ps1` | 1 | 1 | 1 |
| `overclaim-dirty-check-separator` | folder `overclaim-sep-<10 hex>` | 1 | 2 | 1 |
| `conformance-detection` | folder `specrew-conf-det-<32 hex>` | 1 | 1 | 1 |
| Not certain, probably the test framework's | folder `<guid>` | 2 | 2 | 2 |

That is 31 items: 28 folders and 3 files. The times are local. Another session on this laptop could
have created a folder with one of these names in the same minutes, so name and time together do not
prove whose it is. Check each item before any cleanup.
