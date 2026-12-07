import Image from "next/image";
import fish from "@/assets/fish.png";
import { AlertDemo } from "@/components/AlertDemo";
import { Bubbles, Seaweed } from "@/components/Decorations";
import { DOWNLOAD_FILENAME, DOWNLOAD_URL } from "@/lib/download";
import styles from "./page.module.css";

const FEATURES = [
  {
    title: "Fica na barra de menu",
    body: "Observa o endereço do site aberto no navegador e o email que você está lendo. Você não precisa fazer nada.",
  },
  {
    title: "Explica o porquê",
    body: "Se algo parece golpe, o peixinho aparece no canto e diz o motivo em linguagem simples.",
  },
  {
    title: "Tudo no seu Mac",
    body: "Nada da sua tela vai para a internet. Grátis e leve: perto de zero de CPU quando nada está acontecendo.",
  },
];

function DownloadButton({ children }: { children: React.ReactNode }) {
  return (
    <a href={DOWNLOAD_URL} download={DOWNLOAD_FILENAME} className={styles.cta}>
      {children}
    </a>
  );
}

export default function Home() {
  return (
    <div className={styles.page}>
      <header className={styles.header}>
        <div className={styles.brand}>
          <Image src={fish} alt="" className={styles.brandFish} priority />
          <span>Phishing Detector</span>
        </div>
        <a href={DOWNLOAD_URL} download={DOWNLOAD_FILENAME} className={styles.headerCta}>
          Baixar
        </a>
      </header>

      <main>
        <section className={styles.tinted}>
          <Bubbles side="right" />
          <div className={styles.hero}>
            <Image
              src={fish}
              alt="Peixinho azul do Phishing Detector"
              className={styles.heroFish}
              priority
            />
            <h1 className={styles.title}>Phishing Detector</h1>
            <p className={styles.lede}>
              Um peixinho que fica de olho na sua tela e avisa quando algo cheira a golpe.
            </p>
            <div className={styles.ctaRow}>
              <DownloadButton>Baixar para Mac</DownloadButton>
            </div>
          </div>
          <Seaweed side="left" />
        </section>

        <section className={styles.demo}>
          <AlertDemo />
        </section>

        <section className={styles.features}>
          <h2 className={styles.featuresTitle}>
            Você não precisa desconfiar. Ele desconfia por você.
          </h2>
          <div className={styles.grid}>
            {FEATURES.map((f) => (
              <div key={f.title} className={styles.feature}>
                <div className={styles.featureTitle}>{f.title}</div>
                <div className={styles.featureBody}>{f.body}</div>
              </div>
            ))}
          </div>
        </section>

        <section className={`${styles.tinted} ${styles.closingSection}`}>
          <Bubbles side="left" />
          <div className={styles.closing}>
            <h2 className={styles.closingTitle}>Deixe o peixinho de olho</h2>
            <DownloadButton>Baixar para Mac</DownloadButton>
          </div>
          <Seaweed side="right" />
        </section>
      </main>
    </div>
  );
}
