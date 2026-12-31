"use client";

import { useEffect, useState } from "react";

export function Copy({ text }: { text: string }) {
  const [ready, setReady] = useState(false);
  // Counts the presses, so pressing again keeps "Copied" up for its full time.
  const [copied, setCopied] = useState(0);
  useEffect(() => setReady(true), []);
  useEffect(() => {
    if (!copied) return;
    const timer = setTimeout(() => setCopied(0), 2000);
    return () => clearTimeout(timer);
  }, [copied]);
  if (!ready) return null;
  return (
    <>
      <button type="button" className="copy" aria-label="Copy" data-copied={copied || undefined} onClick={() => navigator.clipboard.writeText(text).then(() => setCopied((count) => count + 1), () => {})}>
        <svg viewBox="0 0 20 20" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          <g><rect x="7" y="7" width="10" height="10" rx="2.5" /><path d="M13 4.5A1.5 1.5 0 0 0 11.5 3h-6A2.5 2.5 0 0 0 3 5.5v6A1.5 1.5 0 0 0 4.5 13" /></g>
          <path className="check" pathLength="1" d="m4 10.5 4 4 8-9" />
        </svg>
        <span><span>Copy</span><span>Copied</span></span>
      </button>
      <span className="sr-only" role="status">{copied ? "Copied" : ""}</span>
    </>
  );
}
