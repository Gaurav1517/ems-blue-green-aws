// Shows which release is serving this page (set at build time: VITE_APP_VERSION / VITE_APP_COLOR),
// so a Blue/Green switch is visible in the browser.
const COLORS = {
    blue: 'bg-blue-600',
    green: 'bg-green-600',
};

const VersionBadge = () => {
    const version = import.meta.env.VITE_APP_VERSION || 'dev';
    const color = import.meta.env.VITE_APP_COLOR || '';

    return (
        <div
            className={`fixed bottom-3 right-3 z-50 px-3 py-1 rounded-full text-xs font-semibold text-white shadow ${COLORS[color] || 'bg-gray-500'}`}
            title="Frontend release"
        >
            {version}{color ? ` · ${color}` : ''}
        </div>
    );
};

export default VersionBadge;
