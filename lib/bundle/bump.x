; # x-bundle -- the bundle tool and index on x-lang
;
; ## lib/bundle/bump.x -- move a bundle to another x-lang release
;
; @description Rewrites the (requires-release ...) row of a bundle.xon and
;   leaves every other byte of the file as it was.
; @author Jon Ruttan
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; xon is a form a line, and the shared CI reads the row from a line of its
; own. So each line is read alone, by the codec: the one that reads as a
; (requires-release ...) form is replaced by that form as the codec writes
; it. A row written any other way shares its line with something a
; replaced line would drop, and is refused. What the whole file reads as,
; before and after, is held to differ by that row alone.
(module bundle/bump)

(import x/sys/file)
(import x/codec/xon)
(import bundle/new running-release)

(def %bad (fn (_ text) (error (Str8 append "bundle: " text))))

(def %row? (fn (_ form) (if (pair? form) (eq? (first form) (lit requires-release)) #f)))

; The (requires-release ...) form line holds when read alone, or nil: for a
; line with none, more than one form, or a form left open.
(def %row
  (fn (_ line)
    (if (null? (Str8 index-of "requires-release" line)) ()
      (let ((forms (guard (_ ()) (Xon parse line))))
        (if (if (pair? forms) (null? (rest forms)) #f)
          (if (%row? (first forms)) (first forms) ())
          ())))))

; The release a row names, or nil where it names anything but one string.
(def %row-release
  (fn (_ row)
    (let ((args (rest row)))
      (if (if (pair? args) (null? (rest args)) #f)
        (if (str? (first args)) (first args) ())
        ()))))

; The row naming release, as the codec writes it, without its newline.
(def %row-line
  (fn (_ release)
    (let ((line (Xon emit-form (list (lit requires-release) release))))
      (Str8 sub 0 (- (Str8 length line) 1) line))))

; forms with each (requires-release ...) row naming release: what the file
; read whole must read as once its row is moved.
(def %moved
  (fn (_ forms release)
    (List map (fn (_ f) (if (%row? f) (list (lit requires-release) release) f)) forms)))

; text, the text of a bundle.xon, with its row naming release ->
; (WAS . TEXT), WAS the release the row named.
(def bump-text
  (fn (_ text release)
    (let ((lines (Str8 split "\n" text)))
      (let ((rows (List filter (fn (_ l) (not (null? (%row l)))) lines)))
        (match
          ((str=? release "") (%bad "a release has a name"))
          ((null? rows) (%bad "bundle.xon has no (requires-release \"RELEASE\") row on a line of its own"))
          ((not (null? (rest rows))) (%bad "bundle.xon has more than one (requires-release ...) row"))
          (#t
            (let ((was (%row-release (%row (first rows)))))
              (match
                ((null? was) (%bad "bundle.xon's (requires-release ...) row does not name one release"))
                ((not (str=? (first rows) (%row-line was)))
                  (%bad (Str8 append "bundle.xon's row is not written as " (%row-line was)
                          ": move what shares its line")))
                (#t
                  (let ((now (Str8 join "\n" (List map (fn (_ l) (if (null? (%row l)) l (%row-line release))) lines))))
                    (if (equal? (%moved (Xon parse text) release) (Xon parse now))
                      (pair was now)
                      (%bad "bundle.xon does not read a form a line: its row is inside another form"))))))))))))

; The bundle in dir moved to release, the release of this x where release is
; nil. Answers (WAS . NOW), and writes the file only where they differ.
(def bump!
  (fn (_ dir release)
    (let ((path (Str8 append dir "/bundle.xon"))
          (to (if (null? release) (running-release) release)))
      (match
        ((not (File exists? path)) (%bad (Str8 append "no bundle.xon in " dir)))
        ((null? to) (%bad "this x carries no release stamp: name the release, bump TAG"))
        (#t
          (let ((r (bump-text (File read-all path) to)))
            (do (if (str=? (first r) to) () (File write-all path (rest r)))
                (pair (first r) to))))))))

(provide bundle/bump bump! bump-text)
