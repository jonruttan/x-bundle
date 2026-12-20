; # x-bundle -- the bundle tool and index on x-lang
;
; ## lib/bundle/bump.x -- move a bundle to another x-lang release
;
; @description Rewrites the (requires-release ...) row of a bundle.xon,
;   every other byte of the file kept, and moves the release each of the
;   bundle's other files names with it.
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
(import x/type/assoc)
(import x/type/regex)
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

; A mention is where another file names the release: x-lang's
; tools/bundle-kit/release-refs.sh holds it to the row, and its rule is the
; one read here. A version vN.N.N is x-lang's where "x-lang" stands in the
; 24 characters before it, with no "#" after the name (x-lang#527 is an
; issue) and no other version between. A line carrying "release-ref:
; history" names a past release on purpose, and is left.
(def %name "x-lang")
(def %window 24)
(def %version (Regex compile "v[0-9]+\\.[0-9]+\\.[0-9]+"))

; The (START END) of each version line names as x-lang's.
(def %mentions
  (fn (_ line)
    (first
      (List fold
        (fn (_ acc span)
          (let ((start (first span)) (end (first (rest span))))
            (let ((from (if (> (rest acc) (- start %window)) (rest acc) (- start %window))))
              (let ((win (Str8 sub from (- start from) line)))
                (let ((at (Str8 index-of %name win)))
                  (pair (if (if (null? at) #f (not (Str8 includes? "#" (Str8 sub at (- (Str8 length win) at) win))))
                          (pair span (first acc))
                          (first acc))
                        end))))))
        (pair () 0)
        (Regex find-all-pos line %version)))))

; line with each mention of was naming now. The mentions come last first,
; so a replacement leaves the places of those before it as they were.
(def %moved-line
  (fn (_ line was now)
    (if (if (null? (Str8 index-of %name line)) #t (Str8 includes? "release-ref: history" line)) line
      (List fold
        (fn (_ text span)
          (let ((start (first span)) (end (first (rest span))))
            (if (str=? (Str8 sub start (- end start) text) was)
              (Str8 append (Str8 sub 0 start text) now (Str8 sub end (- (Str8 length text) end) text))
              text)))
        line
        (%mentions line)))))

; text with each mention of was naming now; every other byte kept.
(def bump-mentions
  (fn (_ text was now)
    (Str8 join "\n" (List map (fn (_ l) (%moved-line l was now)) (Str8 split "\n" text)))))

; The paths .gitignore at dir names whole, each without a "/" at its ends.
(def %ignored
  (fn (_ dir)
    (let ((path (Str8 append dir "/.gitignore")))
      (if (not (File exists? path)) ()
        (List flat-map
          (fn (_ l)
            (let ((p (Str8 trim l)))
              (if (if (str=? p "") #t (List any? (fn (_ c) (Str8 includes? c p)) (list "#" "*" "?" "[" "!"))) ()
                (let ((a (if (Str8 starts? "/" p) (Str8 sub 1 (- (Str8 length p) 1) p) p)))
                  (list (if (Str8 ends? "/" a) (Str8 sub 0 (- (Str8 length a) 1) a) a))))))
          (Str8 split "\n" (File read-all path)))))))

; The files under dir a bundle keeps, as paths relative to it: every file
; but bundle.xon, .git, and what .gitignore names whole. A link is not
; followed.
(def %files
  (fn (_ dir)
    (let ((skip (pair "bundle.xon" (pair ".git" (%ignored dir)))))
      (def walk
        (fn (self rel)
          (List flat-map
            (fn (_ e)
              (let ((p (if (str=? rel "") e (Str8 append rel "/" e))))
                (if (List any? (fn (_ s) (str=? s p)) skip) ()
                  (let ((kind (File ltype (Str8 append dir "/" p))))
                    (match
                      ((eq? kind (lit dir)) (self p))
                      ((eq? kind (lit file)) (list p))
                      (#t ()))))))
            (List sort (fn (_ a b) (Str8 <? a b)) (File list-dir (if (str=? rel "") dir (Str8 append dir "/" rel)))))))
      (walk ""))))

; Each file under dir with a mention of was moved to now, written. A file
; the read does not carry whole, such as one holding a NUL, is left.
; Answers the paths written.
(def %move-mentions!
  (fn (_ dir was now)
    (List flat-map
      (fn (_ p)
        (let ((path (Str8 append dir "/" p)))
          (let ((text (File read-all path)))
            (if (not (= (Str8 length text) (Assoc get (lit size) (File stat path)))) ()
              (let ((moved (bump-mentions text was now)))
                (if (str=? moved text) ()
                  (do (File write-all path moved) (list p))))))))
      (%files dir))))

; The bundle in dir moved to release, the release of this x where release is
; nil, and each mention of the release it was moved with it. Answers
; (WAS . NOW), and writes a file only where it changes.
(def bump!
  (fn (_ dir release)
    (let ((path (Str8 append dir "/bundle.xon"))
          (to (if (null? release) (running-release) release)))
      (match
        ((not (File exists? path)) (%bad (Str8 append "no bundle.xon in " dir)))
        ((null? to) (%bad "this x carries no release stamp: name the release, bump TAG"))
        (#t
          (let ((r (bump-text (File read-all path) to)))
            (do (if (str=? (first r) to) () (do (File write-all path (rest r)) (%move-mentions! dir (first r) to)))
                (pair (first r) to))))))))

(provide bundle/bump bump! bump-text bump-mentions)
