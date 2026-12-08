'use strict';
'require view';

/*
 * LuCI 菜单入口：直接跳到独立管理页 /gittools/
 * 这样管理页可以保持单 HTML 自包含，不依赖 LuCI 前端版本。
 */
return view.extend({
	load: function () {
		window.location.replace('/gittools/');
		return Promise.resolve();
	},

	render: function () {
		return E('div', { 'class': 'cbi-section' }, [
			E('p', {}, [ _('正在打开 Git 工具…') ]),
			E('p', {}, [
				E('a', { 'href': '/gittools/' }, [ _('如果没有自动跳转，请点击这里') ])
			])
		]);
	}
});
