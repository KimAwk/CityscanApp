const mongoose = require('mongoose');

const categorySchema = new mongoose.Schema({
  code: {
    type: String,
    required: true,
    unique: true
  },
  name_vi: {
    type: String,
    required: true
  },
  default_priority: {
    type: Number,
    default: 1
  }
});

module.exports = mongoose.model('Category', categorySchema);