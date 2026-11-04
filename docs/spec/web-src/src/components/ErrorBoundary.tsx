import { Component, type ReactNode } from 'react';

/** תקלה במסך אחד לא מפילה את כל האפליקציה: רק המסך הזה מציג הודעה וכפתור טעינה מחדש. */
export class ErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false };

  static getDerivedStateFromError() {
    return { failed: true };
  }

  componentDidCatch(error: unknown) {
    console.error('screen crashed', error);
  }

  render() {
    if (!this.state.failed) return this.props.children;
    return (
      <div className="scroll">
        <div className="empty">
          <p>משהו השתבש במסך הזה.</p>
          <button className="secondary" style={{ maxWidth: 240 }} onClick={() => this.setState({ failed: false })}>טעינה מחדש של המסך</button>
        </div>
      </div>
    );
  }
}
