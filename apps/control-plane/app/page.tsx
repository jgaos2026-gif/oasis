export default function ControlPlane() {
  return (
    <main style={{ minHeight: "100vh", display: "grid", placeItems: "center", padding: 32 }}>
      <section style={{ width: "min(720px, 100%)", border: "1px solid #263248", borderRadius: 24, padding: 32, background: "#0b1019" }}>
        <p style={{ color: "#52e0b5", letterSpacing: "0.16em", textTransform: "uppercase" }}>OASIS · Control Plane</p>
        <h1 style={{ fontSize: "clamp(2rem, 7vw, 4.5rem)", margin: "12px 0" }}>System online.</h1>
        <p style={{ color: "#aab6ca", lineHeight: 1.7 }}>The control-plane workspace is connected and ready for the governed interface buildout.</p>
      </section>
    </main>
  );
}
