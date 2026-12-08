#!/usr/bin/env python3
# Vendored unchanged from Fuzzy-Logic-Yetis/Basecamp scripts/doclinks.py at 955bbfe (2026-12-08).
# To update: copy the newer file over this one and change the sha here. Run by scripts/check-docs.sh.
"""doclinks.py: find links and repo paths in markdown docs that don't resolve.

    python scripts/doclinks.py [--root DIR] [PATH ...]

Checks two things in each markdown file:
  - relative markdown links, [text](target) and [ref]: target: the target (without #anchor or ?query) must
    exist, relative to the file's folder (or to the root when it starts with "/");
  - backticked repo paths, `scripts/streams.py` or `docs/herdr/`: a backticked word with a "/" whose first
    part is a top-level file or folder of the root. It must exist from the root (or from the file's folder).
Fenced code blocks are skipped. A target that git ignores (generated files, installed copies) counts as
resolving, since a clean checkout can't have it.

A `.doclinks-ignore` file at the root has one rule per line (# starts a comment), each a root-relative glob:
  doc GLOB      docs that match are not checked (plans that record what they deleted, say);
  target GLOB   targets that match are accepted (another repo's file named the same way, such as Bivouac's
                `docs/handoff.md` mentioned in this repo's docs).
A line in any other form is reported and the run exits 2.

PATHs are files or folders, relative to the root. With none: every markdown file the repo tracks, except
append-only history logs (*-log.md). Files git ignores are never read. The root defaults to the git top
level of the current folder.

Exit 0: nothing broken. 1: broken links or paths, listed as file:line. 2: bad root or arguments.
Read-only; changes nothing.
"""
import fnmatch
import os
import re
import subprocess
import sys
from urllib.parse import unquote

FENCE = re.compile(r"^\s*(```|~~~)")
INLINE_CODE = re.compile(r"(`+)(.+?)\1")
LINK = re.compile(r"!?\[(?:[^\[\]]|\[[^\[\]]*\])*\]\(\s*<?([^)<>\s]+)>?(?:\s+\"[^\"]*\")?\s*\)")
REF_DEF = re.compile(r"^\s{0,3}\[[^\]]+\]:\s*<?(\S+?)>?(?:\s+.*)?$")
SCHEME = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
# A backticked repo path: no spaces, at least one "/", only path characters, not ~ / . $ < % or a URL.
PATH_WORD = re.compile(r"^(?![~/.$<%])[A-Za-z0-9_@+-][A-Za-z0-9_.@+/-]*/[A-Za-z0-9_.@+/-]*$")
LOG_FILE = re.compile(r"-log\.md$", re.I)


def git(root, *args):
    """(stdout, ok) of `git -C root args`; never raises."""
    try:
        r = subprocess.run(["git", "-C", root] + list(args), capture_output=True, text=True, encoding="utf-8",
                           errors="replace", stdin=subprocess.DEVNULL, timeout=30)
        return r.stdout, r.returncode == 0
    except Exception:
        return "", False


def find_root(start):
    out, ok = git(start, "rev-parse", "--show-toplevel")
    return os.path.normpath(out.strip()) if ok and out.strip() else None


class Repo:
    """The root, the files git tracks or would track, and which paths it ignores (none outside git)."""

    def __init__(self, root):
        self.root = os.path.normpath(os.path.abspath(root))
        out, ok = git(self.root, "rev-parse", "--is-inside-work-tree")
        self.is_git = ok and out.strip() == "true"
        self._ignored = {}
        if self.is_git:
            out, _ = git(self.root, "ls-files", "-z", "--cached", "--others", "--exclude-standard")
            self.files = sorted({f for f in out.split("\0") if f})
        else:
            self.files = []
            for d, dirs, names in os.walk(self.root):
                dirs[:] = [x for x in dirs if x != ".git"]
                for n in names:
                    self.files.append(os.path.relpath(os.path.join(d, n), self.root).replace(os.sep, "/"))
            self.files.sort()
        self.top = {f.split("/", 1)[0] for f in self.files}
        self.rules, self.rule_errors = load_ignore(self.root)

    def skipped(self, rel, kind):
        """True when rel (root-relative) matches a .doclinks-ignore rule of that kind ("doc" or "target")."""
        rel = rel.strip("/")
        return any(k == kind and (fnmatch.fnmatchcase(rel, g) or fnmatch.fnmatchcase(rel + "/", g)) for k, g in self.rules)

    def ignored(self, rel):
        """True when git ignores rel (a root-relative path); False outside git."""
        if not self.is_git or not rel:
            return False
        if rel not in self._ignored:
            _out, ok = git(self.root, "check-ignore", "-q", "--no-index", "--", rel)
            self._ignored[rel] = ok
        return self._ignored[rel]

    def rel(self, path):
        """path (absolute) relative to the root with "/" separators, or None when it is outside the root."""
        r = os.path.relpath(os.path.normpath(path), self.root)
        if r == os.pardir or r.startswith(os.pardir + os.sep) or os.path.isabs(r):
            return None
        return "" if r == "." else r.replace(os.sep, "/")


IGNORE_FILE = ".doclinks-ignore"


def load_ignore(root):
    """([(kind, glob)], [problems]) from root/.doclinks-ignore; ([], []) when there is none."""
    try:
        with open(os.path.join(root, IGNORE_FILE), encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return [], []
    rules, problems = [], []
    for n, line in enumerate(lines, 1):
        parts = line.split("#", 1)[0].split()
        if not parts:
            continue
        if len(parts) == 2 and parts[0] in ("doc", "target"):
            rules.append((parts[0], parts[1]))
        else:
            problems.append("%s:%d: expected \"doc GLOB\" or \"target GLOB\", not %r" % (IGNORE_FILE, n, line.strip()))
    return rules, problems


def _resolves(repo, base_dir, target, from_root):
    """True when target exists (or git ignores it), from the root when from_root, else from base_dir."""
    full = os.path.join(repo.root if from_root else base_dir, *[p for p in target.split("/") if p])
    if os.path.exists(full):
        return True
    rel = repo.rel(full)
    return rel is not None and (repo.skipped(rel, "target") or repo.ignored(rel))


def check_text(repo, rel_file, text):
    """[(line number, kind, target)] for every link or repo path in the text that doesn't resolve."""
    base_dir = os.path.dirname(os.path.join(repo.root, *rel_file.split("/")))
    out, fenced = [], False
    for n, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        code = [m.group(2).strip() for m in INLINE_CODE.finditer(line)]
        prose = INLINE_CODE.sub(lambda m: " " * len(m.group(0)), line)
        targets = [m.group(1) for m in LINK.finditer(prose)]
        m = REF_DEF.match(prose)
        if m:
            targets.append(m.group(1))
        for t in targets:
            if SCHEME.match(t) or t.startswith("#") or t.startswith("//"):
                continue  # a URL, a mailto: or an anchor in this file
            path = unquote(t.split("#", 1)[0].split("?", 1)[0])
            if path and not _resolves(repo, base_dir, path.lstrip("/"), path.startswith("/")):
                out.append((n, "link", t))
        for c in code:
            if not PATH_WORD.match(c) or c.split("/", 1)[0] not in repo.top:
                continue
            if not (_resolves(repo, base_dir, c, True) or _resolves(repo, base_dir, c, False)):
                out.append((n, "path", c))
    return out


def targets_for(repo, paths, out=print):
    """(markdown files to check as root-relative paths, problems with the arguments)."""
    problems, chosen = [], []
    if not paths:
        return [f for f in repo.files if f.lower().endswith(".md") and not LOG_FILE.search(f) and not repo.skipped(f, "doc")], problems
    tracked = set(repo.files)
    for p in paths:
        full = p if os.path.isabs(p) else os.path.join(repo.root, p)
        rel = repo.rel(full)
        if rel is None:
            problems.append("%s: outside the root %s" % (p, repo.root))
        elif os.path.isdir(full):
            prefix = rel + "/" if rel else ""
            chosen += [f for f in repo.files if f.startswith(prefix) and f.lower().endswith(".md")]
        elif not os.path.isfile(full):
            problems.append("%s: no such file or folder" % p)
        elif repo.is_git and rel not in tracked:
            out("skipped %s: git ignores it" % rel)
        else:
            chosen.append(rel)
    return sorted(set(chosen)), problems


def status_warnings(root, rel_file, text):
    """For `streams.py lint`: one line per link or path in a status file (text, at rel_file under root) that
    doesn't resolve. [] when root isn't a folder or the file is skipped."""
    if not root or not os.path.isdir(root):
        return []
    repo = Repo(root)
    if repo.skipped(rel_file, "doc"):
        return []
    return ["%s %s doesn't resolve (line %d)" % (kind, t, n) for n, kind, t in check_text(repo, rel_file, text)]


def run(root, paths, out=print):
    """Check and print; returns the exit code."""
    if not root or not os.path.isdir(root):
        out("doclinks: the root %r is not a folder" % (root,))
        return 2
    repo = Repo(root)
    files, problems = targets_for(repo, paths, out)
    problems = repo.rule_errors + problems
    for p in problems:
        out("doclinks: " + p)
    if problems:
        return 2
    broken = 0
    for rel in files:
        try:
            with open(os.path.join(repo.root, *rel.split("/")), encoding="utf-8", errors="replace") as fh:
                text = fh.read()
        except OSError as e:
            out("%s: can't read (%s)" % (rel, e))
            broken += 1
            continue
        for n, kind, t in check_text(repo, rel, text):
            out("%s:%d: %s %s doesn't resolve" % (rel, n, kind, t))
            broken += 1
    out("doclinks: %d file%s checked, %d broken" % (len(files), "" if len(files) == 1 else "s", broken))
    return 1 if broken else 0


def main(argv):
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
    root, paths, i = None, [], 0
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            print(__doc__.strip())
            return 0
        if a == "--root":
            if i + 1 >= len(argv):
                print("doclinks: --root needs a folder", file=sys.stderr)
                return 2
            root = argv[i + 1]
            i += 2
            continue
        if a.startswith("-"):
            print("doclinks: unknown option %s" % a, file=sys.stderr)
            return 2
        paths.append(a)
        i += 1
    if root is None:
        root = find_root(os.getcwd())
        if root is None:
            print("doclinks: not inside a git repository; pass --root DIR", file=sys.stderr)
            return 2
    return run(root, paths)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
