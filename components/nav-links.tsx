"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

export type NavItem = { href: string; label: string };

export function NavLinks({ items, orientation }: { items: NavItem[]; orientation: "side" | "bottom" }) {
  const pathname = usePathname();
  const side = orientation === "side";
  return (
    <ul className={side ? "flex flex-col gap-1" : "flex justify-around"}>
      {items.map((item) => {
        const active = pathname === item.href || pathname.startsWith(`${item.href}/`);
        return (
          <li key={item.href} className={side ? "" : "flex-1"}>
            <Link
              href={item.href}
              aria-current={active ? "page" : undefined}
              className={
                (side ? "block rounded-md px-3 py-2 " : "block px-2 py-4 text-center text-sm ") +
                (active ? "bg-brand font-medium text-brand-fg" : "text-slate-700")
              }
            >
              {item.label}
            </Link>
          </li>
        );
      })}
    </ul>
  );
}
