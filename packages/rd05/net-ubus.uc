return {
	connect: () => ({
		call: (object, method) => {
			if (object == 'network.interface' && method == 'dump')
				return json(require('fs').readfile('/tmp/interfaces.json'));
			if ((object == 'network.device' && method == 'status') || (object == 'service' && method == 'get_data'))
				return {};
			die(`Unexpected ubus call: ${object}.${method}`);
		},
		disconnect: () => null
	})
};
