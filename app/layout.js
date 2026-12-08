import './globals.css';
import Footer from './_components/Footer';

export const metadata = {
  title: '퀴즈 대회',
  description: '공정한 온라인 퀴즈 대회',
};

export default function RootLayout({ children }) {
  return (
    <html lang="ko">
      <body>
        {children}
        <Footer />
      </body>
    </html>
  );
}
