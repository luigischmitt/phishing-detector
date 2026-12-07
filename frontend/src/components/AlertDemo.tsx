import Image from "next/image";
import mascotPhishing from "@/assets/mascot-phishing.png";
import styles from "./AlertDemo.module.css";

/**
 * A static mock of a browser window showing a lookalike bank URL, with the
 * fish's alert popping up in the corner, the way the real app does.
 */
export function AlertDemo() {
  return (
    <div className={styles.window}>
      <div className={styles.chrome}>
        <span className={styles.dot} />
        <span className={styles.dot} />
        <span className={styles.dot} />
        <span className={styles.address}>itau.com.br.verifica.ru/login</span>
      </div>

      <div className={styles.body}>
        <div className={styles.skeleton} aria-hidden="true">
          <span style={{ width: "40%" }} />
          <span style={{ width: "85%" }} />
          <span style={{ width: "70%" }} />
          <span style={{ width: "55%" }} />
          <span className={styles.field} style={{ marginTop: 12 }} />
          <span className={styles.field} />
        </div>

        <div className={styles.alertWrap}>
          <div className={styles.alert} role="img" aria-label="Exemplo de alerta do Phishing Detector">
            <div className={styles.alertHeader}>
              <span className={styles.alertTitle}>It&apos;s bait! Don&apos;t bite!</span>
              <span className={styles.badge}>Phishing</span>
            </div>
            <div className={styles.host}>
              <span className={styles.hostMuted}>itau.com.br.</span>
              <b>verifica.ru</b>
            </div>
            <div className={styles.reason}>
              <span>•</span>
              <span>Esse site está fingindo ser o Itaú: o endereço real é verifica.ru</span>
            </div>
            <div className={styles.actions}>
              <span className={styles.primary}>Got it</span>
              <span className={styles.secondary}>This is safe</span>
            </div>
          </div>
          <Image src={mascotPhishing} alt="" className={styles.mascot} />
        </div>
      </div>
    </div>
  );
}
