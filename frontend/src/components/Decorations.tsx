import styles from "./Decorations.module.css";

/** Faint rising bubbles used as background decoration. */
export function Bubbles({ side }: { side: "left" | "right" }) {
  return (
    <div aria-hidden="true" className={`${styles.bubbles} ${styles[side]}`}>
      <span style={{ left: 60, top: 0, width: 46, height: 46 }} />
      <span style={{ left: 20, top: 64, width: 26, height: 26 }} />
      <span style={{ left: 78, top: 104, width: 34, height: 34 }} />
      <span style={{ left: 40, top: 160, width: 16, height: 16 }} />
    </div>
  );
}

/** Faint seaweed fronds anchored to the bottom of a section. */
export function Seaweed({ side }: { side: "left" | "right" }) {
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 160 320"
      className={`${styles.seaweed} ${styles[side]}`}
    >
      <path d="M78 320 C 52 262, 102 222, 76 164 S 98 70, 74 14" strokeWidth="12" />
      <path d="M40 320 C 22 280, 58 250, 40 206 S 56 140, 34 104" strokeWidth="9" />
      <path d="M118 320 C 138 284, 104 256, 122 216 S 110 170, 128 140" strokeWidth="8" />
    </svg>
  );
}
