"use client";

import { useEffect, useState } from "react";

export function Copy({ text }: { text: string }) {
  const [state, setState] = useState<"off" | "ready" | "copied">("off");
  useEffect(() => setState("ready"), []);
  useEffect(() => {
    if (state !== "copied") return;
    const timer = setTimeout(() => setState("ready"), 2000);
    return () => clearTimeout(timer);
  }, [state]);
  if (state === "off") return null;
  return (
    <button type="button" className="copy" aria-live="polite" onClick={() => navigator.clipboard.writeText(text).then(() => setState("copied"), () => {})}>
      {state === "copied" ? "Copied" : "Copy"}
    </button>
  );
}
