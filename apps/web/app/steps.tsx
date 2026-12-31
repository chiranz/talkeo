"use client";

import { type CSSProperties, type PointerEvent, type ReactNode, useEffect, useRef } from "react";

/** Words that show a small panel on hover, and on a tap or Enter, which the browser handles even without JavaScript. */
export function Steps({ id, words, children }: { id: string; words: string; children: ReactNode }) {
  const panel = useRef<HTMLSpanElement>(null), leaving = useRef(0);
  useEffect(() => () => clearTimeout(leaving.current), []);
  const mouse = (act: () => void) => (event: PointerEvent) => {
    if (event.pointerType !== "mouse") return;
    clearTimeout(leaving.current);
    act();
  };
  const show = mouse(() => { if (!panel.current?.matches(":popover-open")) panel.current?.showPopover(); });
  // Leaves time to move from the words to the panel.
  const hide = mouse(() => { leaving.current = window.setTimeout(() => panel.current?.hidePopover(), 250); });
  return (
    <>
      <button
        type="button"
        className="steps-link"
        popoverTarget={id}
        style={{ anchorName: `--${id}` } as CSSProperties}
        onPointerEnter={show}
        onPointerLeave={hide}
        // Hovering already opened it, so a mouse click must not close it.
        onClick={(event) => { if ((event.nativeEvent as globalThis.PointerEvent).pointerType === "mouse") event.preventDefault(); }}
      >
        {words}
      </button>
      <span ref={panel} className="steps" id={id} style={{ positionAnchor: `--${id}` } as CSSProperties} popover="auto" role="dialog" aria-label={words} onPointerEnter={show} onPointerLeave={hide}>
        {children}
      </span>
    </>
  );
}
