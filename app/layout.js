import './globals.css';
import Header from './_components/Header';
import Footer from './_components/Footer';

export const metadata = {
  title: '퀴즈 대회',
  description: '공정한 온라인 퀴즈 대회',
};

export default function RootLayout({ children }) {
  return (
    <html lang="ko">
      <body>
        <Header />
        {children}
        {/* build-sha 와 submitter 는 모든 화면 아래에 있어야 한다(R66, R67) */}
        <Footer />
      </body>
    </html>
  );
}
