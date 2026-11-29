# Bump
@weight 1

bundle/bump: the (requires-release ...) row of a bundle.xon, moved to
another release with every other byte kept.

## the row

### it is moved where it stands; comments, blank lines and other rows stay

```bundle
(def text "; bundle.xon -- what this bundle is.\n\n(name \"demo\")\n\n; Helium.\n(dialect he)\n\n(requires-release \"v0.62.0\")\n\n(entry run)\n")
(write (bump-text text "v0.66.0"))
```
---
    ("v0.62.0" . "; bundle.xon -- what this bundle is.\n\n(name \"demo\")\n\n; Helium.\n(dialect he)\n\n(requires-release \"v0.66.0\")\n\n(entry run)\n")

### the release it names already: the text as it was

```bundle
(def text "(name \"demo\")\n(requires-release \"v0.66.0\")\n")
(def r (bump-text text "v0.66.0"))
(write (list (first r) (str=? (rest r) text)))
```
---
    ("v0.66.0" #t)

### a file with no newline at its end keeps none

```bundle
(write (rest (bump-text "(requires-release \"v1\")" "v2")))
```
---
    "(requires-release \"v2\")"

### a row in a comment is no row, and stays

```bundle
(write (rest (bump-text "; (requires-release \"v0\")\n(requires-release \"v1\")\n" "v2")))
```
---
    "; (requires-release \"v0\")\n(requires-release \"v2\")\n"

## refusals

### no row, two rows, a release with no name

```bundle
(write (list (spec-raise (fn (_) (bump-text "(name \"demo\")\n; (requires-release \"v0\")\n" "v2")))
             (spec-raise (fn (_) (bump-text "(requires-release \"v1\")\n(requires-release \"v1\")\n" "v2")))
             (spec-raise (fn (_) (bump-text "(requires-release \"v1\")\n" "")))))
```
---
    ("bundle: bundle.xon has no (requires-release \"RELEASE\") row on a line of its own" "bundle: bundle.xon has more than one (requires-release ...) row" "bundle: a release has a name")

### a row that shares its line, one indented, one that names no release

```bundle
(write (list (spec-raise (fn (_) (bump-text "(requires-release \"v1\") ; held back\n" "v2")))
             (spec-raise (fn (_) (bump-text "  (requires-release \"v1\")\n" "v2")))
             (spec-raise (fn (_) (bump-text "(requires-release v1)\n" "v2")))
             (spec-raise (fn (_) (bump-text "(requires-release \"v1\" \"v2\")\n" "v3")))))
```
---
    ("bundle: bundle.xon's row is not written as (requires-release \"v1\"): move what shares its line" "bundle: bundle.xon's row is not written as (requires-release \"v1\"): move what shares its line" "bundle: bundle.xon's (requires-release ...) row does not name one release" "bundle: bundle.xon's (requires-release ...) row does not name one release")

## a bundle's directory

### its bundle.xon is rewritten, and a second bump writes nothing

```bundle
(def dir (Str8 append spec-root "/bump"))
(spec-clear! dir)
(spec-mkdirs dir)
(def path (Str8 append dir "/bundle.xon"))
(File write-all path "; kept\n(name \"demo\")\n(requires-release \"v0.62.0\")\n")
(def a (bump! dir "v0.66.0"))
(def b (bump! dir "v0.66.0"))
(write (list a b (File read-all path)))
```
---
    (("v0.62.0" . "v0.66.0") ("v0.66.0" . "v0.66.0") "; kept\n(name \"demo\")\n(requires-release \"v0.66.0\")\n")

### no release named: the release of this x, refused by an x with no stamp

```bundle
(def dir (Str8 append spec-root "/bump"))
(spec-clear! dir)
(spec-mkdirs dir)
(File write-all (Str8 append dir "/bundle.xon") "(requires-release \"v0.1.0\")\n")
(def here (running-release))
(write (if (null? here)
         (str=? (spec-raise (fn (_) (bump! dir ()))) "bundle: this x carries no release stamp: name the release, bump TAG")
         (equal? (bump! dir ()) (pair "v0.1.0" here))))
```
---
    #t

### a directory with no bundle.xon

```bundle
(def dir (Str8 append spec-root "/bump"))
(spec-clear! dir)
(spec-mkdirs dir)
(write (Str8 ends? "/bump" (spec-raise (fn (_) (bump! dir "v1")))))
```
---
    #t

## the command

### more than one release is status 2

```bundle
(write (bundle-main (list "bump" "v1" "v2")))
```
---
    2
