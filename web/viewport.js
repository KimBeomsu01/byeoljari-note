// 모바일 브라우저의 아래 도구 막대(아이폰 사파리 주소창 등)가 앱 위에 떠서 아래쪽을 가릴 때 그 높이를 앱에 알려 준다.
// 앱은 모바일 탭을 그만큼 올리고, 막대가 나오고 들어갈 때 탭이 부드럽게 따라 움직인다.
// 키보드가 올라와 크게 줄어든 경우(120px 넘게)는 앱이 따로 처리하므로 0으로 둔다.
window.byeoljariViewport = {
  covered() {
    const vv = window.visualViewport;
    if (!vv || Math.abs(vv.scale - 1) > 0.01) return 0;
    const layout = document.documentElement.clientHeight || window.innerHeight;
    const hidden = layout - (vv.height + vv.offsetTop);
    return hidden > 0.5 && hidden <= 120 ? Math.round(hidden) : 0;
  },
  listen(callback) {
    let last = -1;
    const report = () => {
      const v = window.byeoljariViewport.covered();
      if (v !== last) {
        last = v;
        callback(v);
      }
    };
    const vv = window.visualViewport;
    if (vv) {
      vv.addEventListener('resize', report);
      vv.addEventListener('scroll', report);
    }
    window.addEventListener('resize', report);
    window.addEventListener('orientationchange', report);
    report();
  },
};
