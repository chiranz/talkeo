"use client";

import { useEffect, useRef, useState } from "react";

/** Holds an animation at its start until it is on screen, then plays it once. Without JavaScript the end state shows. */
export function Seen({ className, children }: { className: string; children: React.ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [seen, setSeen] = useState<"no" | "yes">();
  useEffect(() => {
    setSeen("no");
    const observer = new IntersectionObserver(([entry]) => {
      if (!entry.isIntersecting) return;
      setSeen("yes");
      observer.disconnect();
    }, { threshold: 0.45 });
    observer.observe(ref.current!);
    return () => observer.disconnect();
  }, []);
  return <div className={className} ref={ref} data-seen={seen}>{children}</div>;
}
