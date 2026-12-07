"use client";

import Image from "next/image";
import { useState } from "react";
import fish from "@/assets/fish.png";
import styles from "./HeroFish.module.css";

/**
 * The big hero fish. Hovering (or tapping) it plays one short swim; the
 * animation always runs to the end so the fish never snaps back mid-wiggle.
 */
export function HeroFish() {
  const [swimming, setSwimming] = useState(false);

  return (
    <Image
      src={fish}
      alt="Peixinho azul do Phishing Detector"
      className={`${styles.fish} ${swimming ? styles.swimming : ""}`}
      onPointerEnter={() => setSwimming(true)}
      onAnimationEnd={() => setSwimming(false)}
      priority
    />
  );
}
