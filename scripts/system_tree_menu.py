#!/usr/bin/env python3
"""
scripts/system_tree_menu.py
An interactive curses-based tree selector for system dotfiles.
"""

import curses
import os
import sys

def get_file_status(rel_path, system_dir):
    repo_file = os.path.join(system_dir, rel_path)
    target_file = "/" + rel_path

    if os.path.islink(target_file):
        try:
            if os.path.realpath(target_file) == os.path.realpath(repo_file):
                return "stowed"
        except Exception:
            pass

    if os.path.exists(target_file):
        try:
            with open(repo_file, "rb") as f1, open(target_file, "rb") as f2:
                if f1.read() == f2.read():
                    return "match"
                else:
                    return "diff"
        except Exception:
            return "diff"

    return "missing"


class TreeNode:
    def __init__(self, name, rel_path=None, is_dir=False, status=None):
        self.name = name
        self.rel_path = rel_path
        self.is_dir = is_dir
        self.status = status
        self.children = []
        self.parent = None
        self.expanded = True
        self.checked = (status == "stowed")

    def add_child(self, child):
        child.parent = self
        self.children.append(child)

    def get_all_file_nodes(self):
        if not self.is_dir:
            return [self]
        files = []
        for c in self.children:
            files.extend(c.get_all_file_nodes())
        return files

    def get_check_state(self):
        if not self.is_dir:
            return "[✓]" if self.checked else "[ ]"
        file_nodes = self.get_all_file_nodes()
        if not file_nodes:
            return "[ ]"
        checked_count = sum(1 for f in file_nodes if f.checked)
        if checked_count == len(file_nodes):
            return "[✓]"
        elif checked_count > 0:
            return "[-]"
        else:
            return "[ ]"

    def toggle_check(self):
        if not self.is_dir:
            self.checked = not self.checked
        else:
            files = self.get_all_file_nodes()
            all_checked = all(f.checked for f in files)
            new_state = not all_checked
            for f in files:
                f.checked = new_state


def build_tree(system_dir):
    files = []
    for root, _, filenames in os.walk(system_dir):
        for f in filenames:
            rel = os.path.relpath(os.path.join(root, f), system_dir)
            files.append(rel)
    files.sort()

    root_node = TreeNode("", is_dir=True)

    for p in files:
        parts = p.split("/")
        curr = root_node
        for i, part in enumerate(parts):
            is_last = (i == len(parts) - 1)
            child = next((c for c in curr.children if c.name == part), None)
            if not child:
                status = get_file_status(p, system_dir) if is_last else None
                child = TreeNode(part, rel_path=p if is_last else None, is_dir=not is_last, status=status)
                curr.add_child(child)
            curr = child

    # Sort children: directories first, then alphabetically
    def sort_children(node):
        node.children.sort(key=lambda c: (not c.is_dir, c.name.lower()))
        for c in node.children:
            if c.is_dir:
                sort_children(c)

    sort_children(root_node)
    return root_node


def flatten_tree(root_node):
    flat = []

    def traverse(node, depth):
        for child in node.children:
            flat.append((child, depth))
            if child.is_dir and child.expanded:
                traverse(child, depth + 1)

    traverse(root_node, 0)
    return flat


def curses_menu(stdscr, root_node):
    curses.curs_set(0)
    curses.use_default_colors()

    # Define color pairs if supported
    has_colors = curses.has_colors()
    if has_colors:
        curses.start_color()
        try:
            curses.init_pair(1, curses.COLOR_CYAN, -1)     # stowed
            curses.init_pair(2, curses.COLOR_GREEN, -1)    # match
            curses.init_pair(3, curses.COLOR_YELLOW, -1)   # diff
            curses.init_pair(4, curses.COLOR_RED, -1)      # missing
            curses.init_pair(5, curses.COLOR_BLUE, -1)     # directory / brackets
            curses.init_pair(6, curses.COLOR_BLACK, curses.COLOR_CYAN) # button
        except Exception:
            pass

    COLOR_STOWED = curses.color_pair(1) if has_colors else 0
    COLOR_MATCH = curses.color_pair(2) if has_colors else 0
    COLOR_DIFF = curses.color_pair(3) if has_colors else 0
    COLOR_MISSING = curses.color_pair(4) if has_colors else 0
    COLOR_DIR = curses.color_pair(5) | curses.A_BOLD if has_colors else curses.A_BOLD
    COLOR_BTN = curses.color_pair(6) | curses.A_BOLD if has_colors else curses.A_REVERSE

    cursor_idx = 0
    scroll_offset = 0

    while True:
        max_y, max_x = stdscr.getmaxyx()
        stdscr.erase()

        # Header
        title = " Stow System Files — Interactive Tree "
        sub = "Space: toggle  |  Enter/→/←: fold  |  a: all  |  c: confirm & apply  |  q: cancel"
        stdscr.attron(curses.A_BOLD)
        stdscr.addstr(0, max(0, (max_x - len(title)) // 2), title[:max_x - 1])
        stdscr.attroff(curses.A_BOLD)

        stdscr.addstr(1, 2, "─" * min(max_x - 4, 80))

        # Flatten current tree
        flat_items = flatten_tree(root_node)

        # Count stats
        all_files = root_node.get_all_file_nodes()
        total_files = len(all_files)
        checked_files = sum(1 for f in all_files if f.checked)

        # Apply Button at item 0 (we simulate an item list with: 0 = [ Apply Button ], 1..N = items)
        total_list_items = len(flat_items) + 1

        if cursor_idx >= total_list_items:
            cursor_idx = max(0, total_list_items - 1)

        # Viewport
        header_lines = 3
        footer_lines = 2
        view_height = max(1, max_y - header_lines - footer_lines)

        # Adjust scroll offset
        if cursor_idx < scroll_offset:
            scroll_offset = cursor_idx
        elif cursor_idx >= scroll_offset + view_height:
            scroll_offset = cursor_idx - view_height + 1

        # Draw list
        for view_y in range(view_height):
            item_idx = scroll_offset + view_y
            if item_idx >= total_list_items:
                break

            draw_y = header_lines + view_y
            is_active = (item_idx == cursor_idx)

            if item_idx == 0:
                # The Apply Button
                btn_text = f" [✓ Apply & Stow ({checked_files}/{total_files} selected)] "
                if is_active:
                    stdscr.attron(curses.A_REVERSE | curses.A_BOLD)
                    stdscr.addstr(draw_y, 4, btn_text[:max_x - 5])
                    stdscr.attroff(curses.A_REVERSE | curses.A_BOLD)
                else:
                    stdscr.attron(COLOR_BTN)
                    stdscr.addstr(draw_y, 4, btn_text[:max_x - 5])
                    stdscr.attroff(COLOR_BTN)
                continue

            node, depth = flat_items[item_idx - 1]
            indent = "  " * depth
            check_box = node.get_check_state()

            # Selection bar
            line_attr = curses.A_REVERSE if is_active else curses.A_NORMAL

            if node.is_dir:
                fold_icon = "▾ " if node.expanded else "▸ "
                file_count = len(node.get_all_file_nodes())
                checked_count = sum(1 for f in node.get_all_file_nodes() if f.checked)
                summary = f" ({checked_count}/{file_count})"
                text = f"{indent}{fold_icon}{check_box} {node.name}/{summary}"

                if is_active:
                    stdscr.attron(line_attr)
                    stdscr.addstr(draw_y, 2, f"{text:<{max_x - 4}}"[:max_x - 3])
                    stdscr.attroff(line_attr)
                else:
                    stdscr.attron(COLOR_DIR)
                    stdscr.addstr(draw_y, 2, text[:max_x - 3])
                    stdscr.attroff(COLOR_DIR)

            else:
                # File item
                text = f"{indent}  {check_box} {node.name}"
                status_str = ""
                st_color = curses.A_NORMAL

                if node.status == "stowed":
                    status_str = "[stowed]"
                    st_color = COLOR_STOWED
                elif node.status == "match":
                    status_str = "[exists, match]"
                    st_color = COLOR_MATCH
                elif node.status == "diff":
                    status_str = "[exists, diff]"
                    st_color = COLOR_DIFF
                else:
                    status_str = "[not on system]"
                    st_color = COLOR_MISSING

                if is_active:
                    full_line = f"{text:<46} {status_str}"
                    stdscr.attron(line_attr)
                    stdscr.addstr(draw_y, 2, f"{full_line:<{max_x - 4}}"[:max_x - 3])
                    stdscr.attroff(line_attr)
                else:
                    stdscr.addstr(draw_y, 2, text[:max_x - 3])
                    if len(text) < max_x - 25:
                        stdscr.attron(st_color)
                        stdscr.addstr(draw_y, max(46, len(text) + 4), status_str[:max_x - 50])
                        stdscr.attroff(st_color)

        # Footer
        stdscr.addstr(max_y - 2, 2, "─" * min(max_x - 4, 80))
        stdscr.attron(curses.A_DIM)
        stdscr.addstr(max_y - 1, 2, sub[:max_x - 3])
        stdscr.attroff(curses.A_DIM)

        stdscr.refresh()

        # Handle input
        key = stdscr.getch()

        if key in (ord('q'), ord('Q'), 27):  # q or Esc
            return None

        elif key in (curses.KEY_UP, ord('k')):
            if cursor_idx > 0:
                cursor_idx -= 1

        elif key in (curses.KEY_DOWN, ord('j')):
            if cursor_idx < total_list_items - 1:
                cursor_idx += 1

        elif key in (curses.KEY_PPAGE,):  # Page Up
            cursor_idx = max(0, cursor_idx - view_height)

        elif key in (curses.KEY_NPAGE,):  # Page Down
            cursor_idx = min(total_list_items - 1, cursor_idx + view_height)

        elif key == ord(' '):  # Space
            if cursor_idx == 0:
                # Pressed space on Apply button
                return [f.rel_path for f in all_files if f.checked]
            else:
                node, _ = flat_items[cursor_idx - 1]
                node.toggle_check()

        elif key in (curses.KEY_RIGHT, ord('l')):
            if cursor_idx > 0:
                node, _ = flat_items[cursor_idx - 1]
                if node.is_dir and not node.expanded:
                    node.expanded = True

        elif key in (curses.KEY_LEFT, ord('h')):
            if cursor_idx > 0:
                node, _ = flat_items[cursor_idx - 1]
                if node.is_dir and node.expanded:
                    node.expanded = False

        elif key in (curses.KEY_ENTER, 10, 13):
            if cursor_idx == 0:
                return [f.rel_path for f in all_files if f.checked]
            else:
                node, _ = flat_items[cursor_idx - 1]
                if node.is_dir:
                    node.expanded = not node.expanded
                else:
                    node.toggle_check()

        elif key in (ord('c'), ord('C'), ord('y'), ord('Y'), curses.KEY_F10):
            # Confirm
            return [f.rel_path for f in all_files if f.checked]

        elif key in (ord('a'), ord('A')):
            # Toggle all
            all_checked = all(f.checked for f in all_files)
            for f in all_files:
                f.checked = not all_checked

        elif key in (ord('e'), ord('E')):
            # Expand all
            def expand_all(n):
                if n.is_dir:
                    n.expanded = True
                    for c in n.children:
                        expand_all(c)
            expand_all(root_node)

        elif key in (ord('w'), ord('W')):
            # Collapse all top-level subdirs
            for c in root_node.children:
                if c.is_dir:
                    c.expanded = False


def main():
    script_dir = os.path.dirname(os.path.realpath(__file__))
    system_dir = os.path.abspath(os.path.join(script_dir, "..", "system"))
    output_file = sys.argv[1] if len(sys.argv) > 1 else None

    if not os.path.isdir(system_dir):
        sys.stderr.write(f"Error: system directory not found at {system_dir}\n")
        sys.exit(1)

    root_node = build_tree(system_dir)

    try:
        selected_paths = curses.wrapper(curses_menu, root_node)
    except Exception as e:
        sys.stderr.write(f"Tree menu error: {e}\n")
        sys.exit(2)

    if selected_paths is None:
        # Cancelled
        sys.exit(130)

    # Write selected paths
    if output_file:
        with open(output_file, "w", encoding="utf-8") as f:
            for p in selected_paths:
                f.write(f"{p}\n")
    else:
        for p in selected_paths:
            print(p)


if __name__ == "__main__":
    main()
