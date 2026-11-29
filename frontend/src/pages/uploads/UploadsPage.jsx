import { useState } from 'react';
import { uploadFile } from '../../api/uploadAPI';

// Missing from the upstream repo (AppRouter imported it but it was never committed).
// The backend only exposes POST /api/uploads, so this page lists files uploaded in this session.
const MAX_SIZE = 5 * 1024 * 1024; // matches backend multer limit
const ALLOWED = ['image/jpeg', 'image/png', 'application/pdf'];

const formatSize = (bytes) =>
    bytes < 1024 * 1024 ? `${(bytes / 1024).toFixed(1)} KB` : `${(bytes / 1024 / 1024).toFixed(2)} MB`;

const UploadsPage = () => {
    const [file, setFile] = useState(null);
    const [uploads, setUploads] = useState([]);
    const [loading, setLoading] = useState(false);
    const [message, setMessage] = useState({ type: '', text: '' });

    const showMessage = (type, text) => {
        setMessage({ type, text });
        setTimeout(() => setMessage({ type: '', text: '' }), 4000);
    };

    const handleSubmit = async (e) => {
        e.preventDefault();
        if (!file) return showMessage('error', 'Please choose a file');
        if (!ALLOWED.includes(file.type)) return showMessage('error', 'Only JPG, PNG, and PDF files are allowed');
        if (file.size > MAX_SIZE) return showMessage('error', 'File must be 5 MB or smaller');

        setLoading(true);
        try {
            const formData = new FormData();
            formData.append('file', file);
            const res = await uploadFile(formData);
            setUploads((prev) => [res.data.data, ...prev]);
            setFile(null);
            e.target.reset();
            showMessage('success', 'File uploaded successfully');
        } catch (err) {
            const msg = err.response && err.response.data && err.response.data.message
                ? err.response.data.message
                : 'Upload failed';
            showMessage('error', msg);
        } finally {
            setLoading(false);
        }
    };

    return (
        <div className="space-y-6">
            <div>
                <h1 className="text-2xl font-bold text-gray-900">Uploads</h1>
                <p className="text-sm text-gray-500 mt-1">Upload documents (JPG, PNG, PDF, max 5 MB)</p>
            </div>

            {message.text && (
                <div className={`px-4 py-3 rounded-lg text-sm ${message.type === 'success'
                    ? 'bg-green-50 text-green-700 border border-green-200'
                    : 'bg-red-50 text-red-700 border border-red-200'}`}>
                    {message.text}
                </div>
            )}

            <form onSubmit={handleSubmit} className="bg-white rounded-2xl shadow-sm border border-gray-100 p-6 flex flex-col sm:flex-row gap-4 sm:items-center">
                <input
                    type="file"
                    accept=".jpg,.jpeg,.png,.pdf"
                    onChange={(e) => setFile(e.target.files[0] || null)}
                    className="flex-1 text-sm text-gray-700 file:mr-4 file:py-2 file:px-4 file:rounded-lg file:border-0 file:bg-gray-100 file:text-gray-700 hover:file:bg-gray-200"
                />
                <button
                    type="submit"
                    disabled={loading}
                    className="px-5 py-2 rounded-lg bg-blue-600 text-white text-sm font-medium hover:bg-blue-700 disabled:opacity-50"
                >
                    {loading ? 'Uploading...' : 'Upload'}
                </button>
            </form>

            <div className="bg-white rounded-2xl shadow-sm border border-gray-100 overflow-hidden">
                <div className="px-6 py-4 border-b border-gray-100">
                    <h2 className="text-base font-semibold text-gray-900">Uploaded this session</h2>
                </div>
                {uploads.length === 0 ? (
                    <p className="px-6 py-8 text-sm text-gray-400 text-center">No files uploaded yet</p>
                ) : (
                    <table className="w-full text-sm">
                        <thead className="bg-gray-50 text-gray-500 text-left">
                            <tr>
                                <th className="px-6 py-3 font-medium">File</th>
                                <th className="px-6 py-3 font-medium">Type</th>
                                <th className="px-6 py-3 font-medium">Size</th>
                                <th className="px-6 py-3 font-medium">Uploaded</th>
                            </tr>
                        </thead>
                        <tbody className="divide-y divide-gray-100">
                            {uploads.map((u) => (
                                <tr key={u.id}>
                                    <td className="px-6 py-3 text-gray-900">{u.original_name || u.file_name}</td>
                                    <td className="px-6 py-3 text-gray-500">{u.file_type}</td>
                                    <td className="px-6 py-3 text-gray-500">{formatSize(u.file_size)}</td>
                                    <td className="px-6 py-3 text-gray-500">{new Date(u.createdAt).toLocaleString()}</td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                )}
            </div>
        </div>
    );
};

export default UploadsPage;
