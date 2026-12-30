import type { Metadata } from "next";
import "./globals.css";
export const metadata: Metadata = {
  title: "DEVORA — маркетплейс цифровых продуктов",
  description: "Покупай и продавай Telegram-ботов, исходный код, скрипты и цифровые решения.",
  applicationName: "DEVORA",
};
export default function RootLayout({children}:{children:React.ReactNode}) {
  return <html lang="ru"><body>{children}</body></html>;
}
