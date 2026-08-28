export function getLaunchReadinessStatus(assets: string, constraints: string): "Ready" | "Needs input" {
  return assets.trim() && constraints.trim() ? "Ready" : "Needs input";
}
