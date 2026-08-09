import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "OASIS Control Plane",
  description: "Governed command interface for the OASIS architecture."
};

export default function RootLayout({ children }: Readonly<{ children: ReactNode }>) {
  return (
    <html lang="en">
      <body style={{ margin: 0, background: "#05070b", color: "#f4f7fb", fontFamily: "system-ui, sans-serif" }}>
        {children}
      </body>
    </html>
  );
}
